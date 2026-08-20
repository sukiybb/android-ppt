import 'dart:async';

import 'package:flutter/material.dart';

import '../managers/dictation_manager.dart';
import '../models/question.dart';
import '../services/audio_player_service.dart';
import '../services/word_store.dart';
import '../widgets/app_background.dart';
import '../widgets/glass.dart';
import 'result_screen.dart';

enum _Feedback { correct, wrong }

/// 两阶段混合练习页：
/// - 拼写题：听音 → 系统输入法逐字拼写 → 即时反馈；
/// - 选义题：听音 → 4 个中文释义四选一 → 点击即判对错；
/// - 顶部显示题号（X / 2N 题）与当前阶段（拼写/选择）。
///
/// ## 关键设计：显示题与状态机题分离
/// 状态机（manager）在提交作答后会**立即**切到下一题（`currentQuestion` 已变化），
/// 因此屏幕必须持有独立的 `_displayQuestion` 作为「当前展示/作答的题」：
/// - 提交后反馈（对错高亮、正确答案）**锁定在刚答的题**上展示；
/// - 反馈窗口结束后由定时器统一执行 `_resetAnswerState()` 并推进 `_displayQuestion`，
///   避免「第 1 题答完自动切题后，第 2 题直接跳过作答、瞬间亮出正确答案」。
class DictationScreen extends StatefulWidget {
  final DictationManager manager;
  final AudioPlayerService audio;

  const DictationScreen(
      {super.key, required this.manager, required this.audio});

  @override
  State<DictationScreen> createState() => _DictationScreenState();
}

class _DictationScreenState extends State<DictationScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  /// 当前展示/作答的题目（与 manager.currentQuestion 解耦，见类注释）
  Question? _displayQuestion;

  /// 选义题：当前选中的选项索引（切题时清空）
  int? _selectedOptionIndex;

  /// 是否已提交本道题（反馈窗口内禁止重复点击，切题时清空）
  bool _isSubmitted = false;

  /// 提交后的对错反馈（null = 不显示；切题时清空）
  _Feedback? _answerFeedback;

  /// 答错时展示的正确答案（切题时清空）
  String? _correctAnswer;

  bool _showMeaning = false;
  bool _backAllowed = false; // 用户确认退出后允许返回
  Timer? _advanceTimer;

  /// 当前展示单词是否已在错题本（收藏按钮高亮态，随切题/收藏实时更新）
  bool _currentMarked = false;

  @override
  void initState() {
    super.initState();
    widget.manager.addListener(_onManagerChanged);
    _displayQuestion = widget.manager.currentQuestion;
    _currentMarked = _isMarkedFor(_displayQuestion);
    _speakCurrent();
  }

  @override
  void dispose() {
    widget.manager.removeListener(_onManagerChanged);
    _advanceTimer?.cancel(); // 销毁时取消切题定时器，防止回调泄漏
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// 状态机变化：本轮结束（review/finished）→ 进入结算页。
  /// 注意：取消会话（idle）不会导航，由退出弹窗自行处理返回。
  void _onManagerChanged() {
    if (!mounted) return;
    final DictationManager m = widget.manager;
    if (m.status == DictationStatus.review ||
        m.status == DictationStatus.finished) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ResultScreen(manager: m, audio: widget.audio),
      ));
    }
  }

  void _speakCurrent() {
    final word = _displayQuestion?.word;
    if (word != null) widget.audio.speak(word.word);
  }

  /// 切到下一题时统一重置本道题的作答状态（防止状态残留到下一题）
  void _resetAnswerState() {
    _selectedOptionIndex = null; // 清空选中的选项索引
    _isSubmitted = false; // 清空已提交标志
    _answerFeedback = null; // 清空答案高亮/反馈
    _correctAnswer = null; // 清空正确答案提示
  }

  bool _isMarkedFor(Question? q) =>
      q == null ? false : widget.manager.isMistake(q.word);

  /// 收藏/取消收藏当前单词（错题本，手动模式）
  Future<void> _toggleMistake() async {
    final Question? q = _displayQuestion;
    if (q == null) return;
    final bool added = widget.manager.toggleMistake(q.word);
    // 立即持久化，收藏状态不随退出丢失
    await WordStore().saveMistakes(widget.manager.mistakes);
    if (!mounted) return;
    setState(() => _currentMarked = added);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(added ? '已加入错题本' : '已从错题本移除'),
      duration: const Duration(seconds: 1),
    ));
  }

  /// 拼写题作答
  Future<void> _submitSpelling() async {
    final DictationManager m = widget.manager;
    final Question q = m.currentQuestion!;
    if (_isSubmitted || q.type != QuestionType.spelling) return;
    final String input = _controller.text.trim();
    if (input.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入拼写，或点击「跳过」'), duration: Duration(seconds: 1)),
      );
      return;
    }
    _advanceTimer?.cancel(); // 取消旧的切题定时器，防竞态
    final attempt = m.submitSpelling(input);
    if (!mounted) return; // 最后一题提交后可能已切到结算页
    setState(() {
      _isSubmitted = true;
      _answerFeedback = attempt.correct ? _Feedback.correct : _Feedback.wrong;
      _correctAnswer = attempt.correct ? null : q.word.word;
    });
    _controller.clear();
    _scheduleAdvance();
  }

  /// 选义题作答：点击选项（反馈窗口内禁用，防连击）
  Future<void> _submitChoice(int index) async {
    final DictationManager m = widget.manager;
    final Question q = m.currentQuestion!;
    if (_isSubmitted || q.type != QuestionType.multipleChoice) return;
    _advanceTimer?.cancel(); // 取消旧的切题定时器，防竞态
    final attempt = m.submitChoice(index);
    if (!mounted) return;
    setState(() {
      _isSubmitted = true;
      _selectedOptionIndex = index;
      _answerFeedback = attempt.correct ? _Feedback.correct : _Feedback.wrong;
      _correctAnswer = attempt.correct ? null : q.word.meaning;
    });
    _scheduleAdvance();
  }

  void _skip() {
    final DictationManager m = widget.manager;
    final Question q = m.currentQuestion!;
    if (_isSubmitted) return;
    _advanceTimer?.cancel(); // 取消旧的切题定时器，防竞态
    m.skipCurrent();
    if (!mounted) return;
    setState(() {
      _isSubmitted = true;
      _answerFeedback = _Feedback.wrong;
      _correctAnswer = q.type == QuestionType.spelling ? q.word.word : q.word.meaning;
    });
    _controller.clear();
    _scheduleAdvance();
  }

  /// 反馈展示后自动进入下一题：先取消旧定时器，再统一重置状态并推进显示题。
  void _scheduleAdvance() {
    _advanceTimer?.cancel();
    final DictationManager m = widget.manager;
    _advanceTimer = Timer(const Duration(milliseconds: 1000), () {
      if (!mounted) return;
      setState(() {
        _resetAnswerState();
        _displayQuestion = m.currentQuestion; // 显式推进到下一题
        _currentMarked = _isMarkedFor(_displayQuestion); // 刷新收藏高亮
      });
      final Question? next = _displayQuestion;
      if (next != null) {
        _speakCurrent();
        if (next.type == QuestionType.spelling) {
          _focusNode.requestFocus();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final DictationManager m = widget.manager;
    final Question? question = _displayQuestion;

    return PopScope(
      canPop: _backAllowed,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop) return;
        final bool? leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('结束本次听写？'),
            content: const Text('结束将销毁本轮题目队列，不保存本轮进度。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('继续听写'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('结束听写'),
              ),
            ],
          ),
        );
        if (leave != true) return;
        if (!context.mounted) return;
        // 确认退出：销毁题目队列并切回 idle，主页恢复抽词滑块可用
        widget.manager.cancelSession();
        _backAllowed = true;
        Navigator.of(context).pop();
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          title: Text(m.isReviewMode
              ? '复习听写${m.isReviewRound ? '（错题重听）' : ''}'
              : '第 ${m.roundNumber} 轮听写'
                  '${m.isReviewRound ? '（错题重听）' : ''}'),
          centerTitle: true,
          backgroundColor: Colors.transparent,
          elevation: 0,
          actions: [
            // 手动收藏/取消收藏当前单词到错题本
            IconButton(
              tooltip: _currentMarked ? '取消收藏' : '加入错题本',
              icon: Icon(
                _currentMarked ? Icons.bookmark : Icons.bookmark_border,
                color: _currentMarked
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
              onPressed: _toggleMistake,
            ),
            IconButton(
              tooltip: '朗读单词',
              icon: const Icon(Icons.volume_up),
              onPressed: _speakCurrent,
            ),
            if (question != null &&
                question.type == QuestionType.spelling)
              IconButton(
                tooltip: _showMeaning ? '隐藏释义提示' : '显示释义提示',
                icon: Icon(
                    _showMeaning ? Icons.visibility_off : Icons.visibility),
                onPressed: () =>
                    setState(() => _showMeaning = !_showMeaning),
              ),
          ],
        ),
        body: AppBackground(
          child: SafeArea(
            child: question == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      children: [
                        const SizedBox(height: 16),
                        // 进度：X / 2N 题 + 阶段标记
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                                '${m.currentPosition} / ${m.totalInRound} 题',
                                style:
                                    Theme.of(context).textTheme.titleMedium),
                            const SizedBox(width: 10),
                            _PhaseBadge(
                                isChoice: question.type ==
                                    QuestionType.multipleChoice),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: m.totalInRound == 0
                                ? 0
                                : m.answeredInRound / m.totalInRound,
                            minHeight: 6,
                          ),
                        ),
                        const Spacer(),
                        // 听音区
                        Text(
                          question.type == QuestionType.spelling
                              ? '听发音，拼写单词'
                              : '听发音，选择正确释义',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        IconButton.filledTonal(
                          iconSize: 72,
                          padding: const EdgeInsets.all(24),
                          tooltip: '再听一遍',
                          icon: const Icon(Icons.volume_up),
                          onPressed: _speakCurrent,
                        ),
                        if (_showMeaning &&
                            question.type == QuestionType.spelling &&
                            question.word.meaning.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          GlassSurface(
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                question.word.meaning,
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        // 反馈区（只展示刚答过的那道题的反馈）
                        if (_answerFeedback != null) ...[
                          _buildFeedback(question),
                          const SizedBox(height: 10),
                        ],
                        // 题目区：拼写输入 或 四选一
                        if (question.type == QuestionType.spelling)
                          _buildSpellingArea()
                        else
                          _buildChoiceArea(question),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// 对错反馈
  Widget _buildFeedback(Question q) {
    final bool correct = _answerFeedback == _Feedback.correct;
    final String label = correct
        ? (q.type == QuestionType.spelling ? '拼写正确！' : '选择正确！')
        : (q.type == QuestionType.spelling ? '拼写错误' : '选择错误');
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(correct ? Icons.check_circle : Icons.cancel,
                color: correct ? Colors.green : Colors.redAccent, size: 20),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    color: correct ? Colors.green : Colors.redAccent,
                    fontSize: 16)),
          ],
        ),
        if (!correct && _correctAnswer != null)
          Text('正确答案：$_correctAnswer',
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 18)),
      ],
    );
  }

  /// 拼写题：输入框 + 确认/跳过
  Widget _buildSpellingArea() {
    return Column(
      children: [
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          autofocus: true,
          enabled: !_isSubmitted,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontSize: 24, letterSpacing: 2),
          textAlign: TextAlign.center,
          decoration: InputDecoration(
            hintText: '输入英文拼写…',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: _answerFeedback == _Feedback.correct
                    ? Colors.green
                    : _answerFeedback == _Feedback.wrong
                        ? Colors.redAccent
                        : Colors.grey.shade400,
                width: 2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.indigo, width: 2),
            ),
          ),
          onSubmitted: (_) => _submitSpelling(),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isSubmitted ? null : _skip,
                icon: const Icon(Icons.fast_forward),
                label: const Text('跳过（记错）'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _isSubmitted ? null : _submitSpelling,
                icon: const Icon(Icons.check),
                label: const Text('确认'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 选义题：4 个中文释义选项（A/B/C/D）
  Widget _buildChoiceArea(Question q) {
    const List<String> letters = ['A', 'B', 'C', 'D'];
    return Column(
      children: [
        for (int i = 0; i < q.options.length; i++) ...[
          _buildChoiceOption(q, i, letters[i]),
          if (i < q.options.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildChoiceOption(Question q, int index, String letter) {
    final bool isCorrect = index == q.correctIndex;
    final bool isSelected = _selectedOptionIndex == index;
    Color borderColor = Colors.grey.shade400;
    Color? bg;
    IconData? trailing;
    if (_answerFeedback == _Feedback.correct && isCorrect) {
      borderColor = Colors.green;
      bg = Colors.green.shade50;
      trailing = Icons.check_circle;
    } else if (_answerFeedback == _Feedback.wrong) {
      if (isSelected) {
        borderColor = Colors.redAccent;
        bg = Colors.red.shade50;
        trailing = Icons.cancel;
      } else if (isCorrect) {
        borderColor = Colors.green;
        bg = Colors.green.shade50;
        trailing = Icons.check_circle;
      }
    }
    return InkWell(
      // 反馈窗口内禁用点击，防止连击/竞态导致下一题被提前提交
      onTap: _isSubmitted ? null : () => _submitChoice(index),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: borderColor, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: borderColor, shape: BoxShape.circle),
              child: Text(letter,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(q.options[index],
                  style: const TextStyle(fontSize: 16)),
            ),
            if (trailing != null)
              Icon(trailing,
                  color: borderColor == Colors.green
                      ? Colors.green
                      : Colors.redAccent),
          ],
        ),
      ),
    );
  }
}

/// 阶段标记：拼写阶段 / 选择阶段
class _PhaseBadge extends StatelessWidget {
  final bool isChoice;

  const _PhaseBadge({required this.isChoice});

  @override
  Widget build(BuildContext context) {
    final Color bg = isChoice ? Colors.orange.shade100 : Colors.indigo.shade100;
    final Color fg = isChoice ? Colors.orange.shade900 : Colors.indigo.shade900;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(isChoice ? '选择阶段' : '拼写阶段',
          style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600)),
    );
  }
}
