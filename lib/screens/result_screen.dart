import 'package:flutter/material.dart';

import '../managers/dictation_manager.dart';
import '../models/question.dart';
import '../models/word.dart';
import '../services/audio_player_service.dart';
import '../services/word_store.dart';
import '../widgets/app_background.dart';
import 'dictation_screen.dart';

/// 结算页：展示本轮成绩与错题；
/// 存在错词时自动弹出提示，可一键进入「错题重听」，直到全部单词正确过关；
/// 学习模式通关后持久化学习进度与已学词库，整本完成后提示重置。
class ResultScreen extends StatefulWidget {
  final DictationManager manager;
  final AudioPlayerService audio;

  const ResultScreen(
      {super.key, required this.manager, required this.audio});

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final m = widget.manager;
      if (m.status == DictationStatus.finished) {
        _persistProgress();
        if (!m.isReviewMode && m.bookCompleted) _showBookCompletedDialog();
        return;
      }
      // 存在错词 → 错词入库错题本，并自动提示错题重听
      if (m.status == DictationStatus.review) {
        _persistProgress();
        if (m.wrongWords.isNotEmpty) {
          _showRetryDialog(m.wrongWords.length);
        }
      }
    });
  }

  /// 持久化学习指针、已学词库与错题本
  Future<void> _persistProgress() async {
    final store = WordStore();
    await store.saveLearningIndex(widget.manager.learningIndex);
    await store.saveLearnedWords(widget.manager.learnedWords);
    await store.saveMistakes(widget.manager.mistakes);
  }

  void _showBookCompletedDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🎉 整本词表已完成！'),
        content: const Text('所有单词都已学完。可在首页「已学词库」复习，'
            '或点击「重新开始」清空进度从头再学一轮。'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  void _showRetryDialog(int wrongCount) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('有单词未掌握'),
        content: Text('有 $wrongCount 个单词未掌握（拼写或选义答错）。\n'
            '将仅对这些单词进行「拼写 + 选义」混合重测，直到全部过关。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _startReview();
            },
            child: const Text('开始错题重测'),
          ),
        ],
      ),
    );
  }

  void _startReview() {
    widget.manager.startReviewRound();
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) =>
          DictationScreen(manager: widget.manager, audio: widget.audio),
    ));
  }

  void _restart() {
    widget.manager.restartSession();
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) =>
          DictationScreen(manager: widget.manager, audio: widget.audio),
    ));
  }

  /// 学习模式：下一批；整本已完成时确认后清空已学重新开始
  void _nextBatch() {
    final m = widget.manager;
    if (m.bookCompleted) {
      _confirmRestartBook();
      return;
    }
    m.startNextBatch();
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) =>
          DictationScreen(manager: m, audio: widget.audio),
    ));
  }

  /// 整本重新开始：确认后清空已学进度与已学词库（同步持久化），从第 1 词重学
  Future<void> _confirmRestartBook() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重新开始整本？'),
        content: const Text('所有单词已学完。重新开始将清空学习进度与已学词库，'
            '从第 1 词重新学习（错题本保留）。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('重新开始'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final DictationManager m = widget.manager;
    m.restartBook();
    final WordStore store = WordStore();
    await store.saveLearningIndex(0);
    await store.saveLearnedWords(const []);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => DictationScreen(manager: m, audio: widget.audio),
    ));
  }

  void _goHome() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.manager;
    final RoundResult? result = m.lastRoundResult;
    final bool allPassed = m.status == DictationStatus.finished;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('听写结果'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.home),
          tooltip: '返回首页',
          onPressed: _goHome,
        ),
      ),
      body: AppBackground(
        child: SafeArea(
          child: result == null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('本轮尚未结束'),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                              MaterialPageRoute(
                            builder: (_) => DictationScreen(
                                manager: widget.manager, audio: widget.audio),
                          ));
                        },
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('继续本轮听写'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildHeader(allPassed, result),
                    const SizedBox(height: 16),
                    if (allPassed && m.bookCompleted && !m.isReviewMode) ...[
                      _buildBookCompletedCard(),
                      const SizedBox(height: 16),
                    ],
                    _buildStats(result),
                    if (m.wrongWords.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _buildWrongCard(m.wrongWords),
                    ],
                    const SizedBox(height: 16),
                    _buildDetailTable(result),
                    const SizedBox(height: 24),
                    _buildActions(allPassed, m.wrongWords.length),
                    const SizedBox(height: 24),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool allPassed, RoundResult result) {
    final String title;
    final IconData icon;
    final Color color;
    if (allPassed) {
      if (m.isReviewMode) {
        title = result.round == 1 ? '🎉 复习完成！' : '🎉 错题全部过关！';
      } else if (m.bookCompleted) {
        title = '🎉 整本词表已完成！';
      } else {
        title = result.round == 1 ? '🎉 一次通过！' : '🎉 错题全部过关！';
      }
      icon = Icons.emoji_events;
      color = Colors.amber;
    } else {
      title = '第 ${result.round} 轮结束，有 ${result.wrongWords.length} 个错误';
      icon = Icons.warning_amber_rounded;
      color = Colors.orange;
    }
    return Column(
      children: [
        Icon(icon, size: 56, color: color),
        const SizedBox(height: 8),
        Text(title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        if (allPassed && m.history.length > 1)
          Text('共重听 ${m.history.length - 1} 轮',
              style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }

  Widget _buildBookCompletedCard() {
    return Card(
      color: Theme.of(context).colorScheme.tertiaryContainer,
      child: const Padding(
        padding: EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.auto_awesome, color: Colors.indigo),
            SizedBox(width: 8),
            Expanded(
              child: Text('学习进度已重置：下一批将从第 1 批重新开始；'
                  '所有已学单词可在首页「已学词库」中复习。'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStats(RoundResult result) {
    final int wrong = result.wrongCount;
    final int correct = result.correctCount;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _stat('总题数', '${result.total}'),
            _stat('答对', '$correct', color: Colors.green),
            _stat('答错', '$wrong', color: Colors.redAccent),
            _stat('正确率', '${(result.accuracy * 100).toStringAsFixed(0)}%'),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value, {Color? color}) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color)),
        const SizedBox(height: 2),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _buildWrongCard(List<Word> wrongWords) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('❌ 未掌握（${wrongWords.length} 词，将拼写+选义重测）',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final Word w in wrongWords)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(w.word,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold)),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(w.meaning),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailTable(RoundResult result) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('本轮作答明细',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (int i = 0; i < result.questions.length; i++)
              _buildDetailRow(result, i),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(RoundResult result, int i) {
    final Question q = result.questions[i];
    final QuestionAttempt? attempt = i < result.attempts.length
        ? result.attempts[i]
        : null;
    final bool ok = attempt?.correct ?? false;
    final bool isChoice = q.type == QuestionType.multipleChoice;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ok ? Icons.check_circle : Icons.cancel,
              size: 18,
              color: ok ? Colors.green : Colors.redAccent),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Flexible(
                  child: Text(q.word.word,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 4),
                Text(isChoice ? '🎯' : '⌨️',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              attempt?.userAnswerDisplay ?? '（未作答）',
              style: TextStyle(
                  color: ok ? null : Colors.redAccent,
                  decoration:
                      ok ? TextDecoration.none : TextDecoration.lineThrough),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions(bool allPassed, int wrongCount) {
    return Column(
      children: [
        if (!allPassed) ...[
          FilledButton.icon(
            onPressed: _startReview,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              textStyle:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            icon: const Icon(Icons.refresh),
            label: Text('错题重听（$wrongCount 词）'),
          ),
          const SizedBox(height: 10),
        ],
        if (allPassed && !m.isReviewMode) ...[
          FilledButton.icon(
            onPressed: _nextBatch,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              textStyle:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            icon: Icon(m.bookCompleted
                ? Icons.replay
                : Icons.skip_next),
            label: Text(m.bookCompleted
                ? '重新开始（第 1 批 · ${m.targetCount} 词）'
                : '下一批（第 ${m.batchNumber} 批 · ${m.targetCount} 词）'),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          onPressed: _restart,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          icon: const Icon(Icons.replay),
          label: Text(m.isReviewMode ? '再复习一轮' : '再来一轮（本批）'),
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: _goHome,
          icon: const Icon(Icons.home_outlined),
          label: const Text('返回首页'),
        ),
      ],
    );
  }

  DictationManager get m => widget.manager;
}
