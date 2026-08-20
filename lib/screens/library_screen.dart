import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../managers/dictation_manager.dart';
import '../services/audio_player_service.dart';
import '../services/word_store.dart';
import '../widgets/glass.dart';
import 'dictation_screen.dart';
import 'review_screen.dart';
import 'settings_screen.dart';

/// Tab 2 · 词库：词表统计（名称/总词数/已掌握进度）+ 已学词库管理与一键复习。
/// 极简通透，不承载单词详情列表。
class LibraryScreen extends StatelessWidget {
  final DictationManager manager;
  final AudioPlayerService audio;

  const LibraryScreen(
      {super.key, required this.manager, required this.audio});

  void _openReview(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReviewScreen(manager: manager, audio: audio),
    ));
  }

  void _startAllReview(BuildContext context) {
    final DictationManager m = manager;
    if (m.learnedWords.isEmpty) return;
    m.startReviewSession(m.learnedWords);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => DictationScreen(manager: m, audio: audio),
    ));
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SettingsScreen(
          manager: manager, audio: audio, store: WordStore()),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final DictationManager m = manager;
        final bool hasList = m.wordList.isNotEmpty;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 104),
          children: [
            if (!hasList) _buildEmptyState(context) else ...[
              _buildListCard(context),
              const SizedBox(height: 16),
              _buildLearnedCard(context),
            ],
          ],
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return GlassSurface(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(
          children: [
            const Icon(Icons.menu_book_outlined, size: 56),
            const SizedBox(height: 16),
            const Text('暂无词表',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => _openSettings(context),
              icon: const Icon(Icons.settings_outlined),
              label: const Text('去设置导入'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListCard(BuildContext context) {
    final DictationManager m = manager;
    final int total = m.wordList.length;
    final int learned = m.learnedInCurrentList;
    final double progress =
        total == 0 ? 0 : (learned / total).clamp(0.0, 1.0);
    final String sourceName = SettingsScope.of(context).sourceName;

    return GlassSurface(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.description_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sourceName.isEmpty ? '当前词表' : sourceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                Text('$total 词',
                    style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('已学 $learned',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const Spacer(),
                Text('第 ${m.batchNumber} 批',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: progress, minHeight: 8),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLearnedCard(BuildContext context) {
    final DictationManager m = manager;
    final int count = m.learnedWords.length;
    return GlassSurface(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            const Icon(Icons.school_outlined, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('已学词库',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(count == 0 ? '暂无已学单词' : '共 $count 词',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            TextButton(
              onPressed: count == 0 ? null : () => _startAllReview(context),
              child: const Text('全部复习'),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: count == 0 ? null : () => _openReview(context),
              child: const Text('复习'),
            ),
          ],
        ),
      ),
    );
  }
}
