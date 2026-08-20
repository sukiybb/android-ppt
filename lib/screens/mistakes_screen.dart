import 'package:flutter/material.dart';

import '../managers/dictation_manager.dart';
import '../models/mistake_entry.dart';
import '../services/audio_player_service.dart';
import '../services/word_store.dart';
import '../widgets/glass.dart';
import 'dictation_screen.dart';

/// Tab 3 · 错题本：手动收藏的生词档案（按单词去重），
/// 一键对全部收藏词发起专项循环重听，支持一键清空。
class MistakesScreen extends StatelessWidget {
  final DictationManager manager;
  final AudioPlayerService audio;

  const MistakesScreen(
      {super.key, required this.manager, required this.audio});

  void _startMistakeReview(BuildContext context) {
    final DictationManager m = manager;
    if (m.mistakes.isEmpty) return;
    m.startMistakeReview();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DictationScreen(manager: m, audio: audio),
    ));
  }

  /// 清空错题本（二次确认后清空内存与持久化）
  Future<void> _confirmClear(BuildContext context) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空错题本？'),
        content: const Text('确定要清空所有手动标记的错题吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    manager.clearMistakes();
    await WordStore().saveMistakes(const []);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final List<MistakeEntry> mistakes = manager.mistakes;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 104),
          children: [
            _buildHeader(context, mistakes.length),
            const SizedBox(height: 16),
            if (mistakes.isEmpty)
              _buildEmptyState()
            else
              _buildMistakeList(context, mistakes),
          ],
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, int count) {
    return GlassSurface(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            const Icon(Icons.error_outline, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('错题本',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text('共 $count 词',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: count == 0 ? null : () => _startMistakeReview(context),
              icon: const Icon(Icons.refresh),
              label: const Text('专项重听'),
            ),
            if (count > 0) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: '清空错题本',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _confirmClear(context),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return GlassSurface(
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Column(
          children: [
            Icon(Icons.verified_outlined, size: 56),
            SizedBox(height: 16),
            Text('暂无错题',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _buildMistakeList(BuildContext context, List<MistakeEntry> mistakes) {
    return GlassSurface(
      child: Column(
        children: [
          for (int i = 0; i < mistakes.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _buildRow(context, mistakes[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, MistakeEntry entry) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(entry.word.word,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          Expanded(
            flex: 3,
            child: Text(entry.word.meaning),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (entry.count > 1)
                Text('×${entry.count}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.error,
                    )),
              Text(_fmtTime(entry.lastWrongAt),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ],
      ),
    );
  }

  String _fmtTime(DateTime t) {
    final DateTime now = DateTime.now();
    final DateTime day = DateTime(t.year, t.month, t.day);
    final DateTime today = DateTime(now.year, now.month, now.day);
    final int diff = today.difference(day).inDays;
    if (diff == 0) return '今天';
    if (diff == 1) return '昨天';
    if (diff < 7) return '$diff 天前';
    return '${t.month}月${t.day}日';
  }
}
