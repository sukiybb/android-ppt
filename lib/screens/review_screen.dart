import 'package:flutter/material.dart';

import '../managers/dictation_manager.dart';
import '../models/word.dart';
import '../services/audio_player_service.dart';
import '../widgets/app_background.dart';
import 'dictation_screen.dart';

/// 已学词库 / 历史复习页：
/// - 按学习时间或词表原序查看所有已学单词；
/// - 自定义复习数量（10/20/50）或全部复习，批内乱序 + 错题循环重听。
class ReviewScreen extends StatefulWidget {
  final DictationManager manager;
  final AudioPlayerService audio;

  const ReviewScreen({super.key, required this.manager, required this.audio});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  int _limit = 10;
  bool _all = false;
  bool _sortByListOrder = false;

  /// 按词表原序排序的已学词库（不在当前词表中的排最后）
  List<Word> _sortedByList(List<Word> learned) {
    final Map<String, int> order = {};
    for (int i = 0; i < widget.manager.wordList.length; i++) {
      order[widget.manager.wordList[i].word.toLowerCase()] = i;
    }
    final List<Word> list = List.of(learned);
    list.sort((a, b) {
      final int ia = order[a.word.toLowerCase()] ?? 1 << 30;
      final int ib = order[b.word.toLowerCase()] ?? 1 << 30;
      return ia.compareTo(ib);
    });
    return list;
  }

  List<Word> get _displayed =>
      _sortByListOrder ? _sortedByList(widget.manager.learnedWords) : widget.manager.learnedWords;

  void _startReview() {
    final learned = widget.manager.learnedWords;
    if (learned.isEmpty) return;
    widget.manager.startReviewSession(learned, limit: _all ? null : _limit);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          DictationScreen(manager: widget.manager, audio: widget.audio),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('已学词库 · 复习'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: AppBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: widget.manager,
            builder: (context, _) {
              final learned = widget.manager.learnedWords;
              if (learned.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.school_outlined, size: 56,
                            color: Colors.grey),
                        SizedBox(height: 12),
                        Text('暂无已学单词',
                            style: TextStyle(fontSize: 16)),
                      ],
                    ),
                  ),
                );
              }
              final displayed = _displayed;
              return Column(
                children: [
                  _buildControls(learned.length),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: displayed.length,
                      itemBuilder: (context, i) {
                        final Word w = displayed[i];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.check_circle,
                              color: Colors.green, size: 18),
                          title: Text(w.word,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600)),
                          subtitle: Text(w.meaning),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildControls(int total) {
    final bool canStart = total > 0;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('共 $total 词',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('学习时间')),
                  ButtonSegment(value: true, label: Text('词表原序')),
                ],
                selected: {_sortByListOrder},
                onSelectionChanged: (s) =>
                    setState(() => _sortByListOrder = s.first),
                showSelectedIcon: false,
                style: const ButtonStyle(
                    visualDensity: VisualDensity.compact),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('复习数量', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final int v in [10, 20, 50])
                ChoiceChip(
                  label: Text('$v 词'),
                  selected: !_all && _limit == v,
                  onSelected: (_) => setState(() {
                    _all = false;
                    _limit = v;
                  }),
                ),
              ChoiceChip(
                label: Text('全部（$total 词）'),
                selected: _all,
                onSelected: (_) => setState(() => _all = true),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: canStart ? _startReview : null,
              icon: const Icon(Icons.refresh),
              label: Text(_all
                  ? '全部复习（$total 词）'
                  : '开始复习（${_limit.clamp(1, total)} 词）'),
            ),
          ),
        ],
      ),
    );
  }
}
