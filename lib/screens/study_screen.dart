import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../managers/dictation_manager.dart';
import '../models/word.dart';
import '../services/audio_player_service.dart';
import '../services/word_store.dart';
import '../widgets/glass.dart';
import 'dictation_screen.dart';
import 'result_screen.dart';
import 'settings_screen.dart';

/// Tab 1 · 背词：进度大字卡 + 抽词量滑块 + 开始听写主操作。
/// 极简通透，无冗余说明文字。
class StudyScreen extends StatefulWidget {
  final DictationManager manager;
  final AudioPlayerService audio;

  const StudyScreen(
      {super.key, required this.manager, required this.audio});

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  void _startDictation() {
    final DictationManager m = widget.manager;
    if (m.wordList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在设置中导入词表')),
      );
      return;
    }
    if (m.unlearnedWords.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('所有单词已学完，可在设置中重置进度重新开始')),
      );
      return;
    }
    final int maxSelect = m.wordList.length.clamp(5, 50);
    final int n = SettingsScope.of(context).dictCount.clamp(5, maxSelect);
    m.startSession(m.wordList, n);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          DictationScreen(manager: m, audio: widget.audio),
    ));
  }

  /// 是否有进行中的会话（active/review）——期间禁用抽词滑块与开始按钮
  bool get _inSession {
    final DictationStatus s = widget.manager.status;
    return s == DictationStatus.active || s == DictationStatus.review;
  }

  void _resumeSession() {
    final DictationManager m = widget.manager;
    if (m.status == DictationStatus.active) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            DictationScreen(manager: m, audio: widget.audio),
      ));
    } else if (m.status == DictationStatus.review) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ResultScreen(manager: m, audio: widget.audio),
      ));
    }
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SettingsScreen(
        manager: widget.manager,
        audio: widget.audio,
        store: WordStore(),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.manager,
      builder: (context, _) {
        final DictationManager m = widget.manager;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 104),
          children: [
            if (m.status != DictationStatus.idle &&
                m.status != DictationStatus.finished)
              _buildResumeBanner(),
            if (m.wordList.isEmpty)
              _buildEmptyState()
            else ...[
              _buildProgressCard(),
              const SizedBox(height: 16),
              _buildCountCard(),
              const SizedBox(height: 16),
              _buildPreviewCard(),
              const SizedBox(height: 24),
              _buildStartButton(),
            ],
          ],
        );
      },
    );
  }

  Widget _buildResumeBanner() {
    final DictationManager m = widget.manager;
    final String text = m.status == DictationStatus.active
        ? '继续听写 · 第 ${m.roundNumber} 轮'
        : '第 ${m.roundNumber} 轮 · ${m.wrongWords.length} 个错词';
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassSurface(
        borderRadius: BorderRadius.circular(20),
        child: ListTile(
          leading: const Icon(Icons.play_circle_fill),
          title: Text(text,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          trailing: FilledButton(
            onPressed: _resumeSession,
            child: const Text('继续'),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return GlassSurface(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(
          children: [
            const Icon(Icons.library_books_outlined, size: 56),
            const SizedBox(height: 16),
            const Text('暂无词表',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _openSettings,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('去设置导入'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressCard() {
    final DictationManager m = widget.manager;
    final int total = m.wordList.length;
    final int learned = m.learnedInCurrentList;
    final double progress =
        total == 0 ? 0 : (learned / total).clamp(0.0, 1.0);
    return GlassSurface(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('学习进度',
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(color: Theme.of(context).colorScheme.primary)),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$learned',
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                ),
                const SizedBox(width: 6),
                Text(' / $total 词',
                    style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                Text('第 ${m.batchNumber} 批',
                    style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCountCard() {
    final AppSettings settings = SettingsScope.of(context);
    final DictationManager m = widget.manager;
    final int maxSelect = m.wordList.length.clamp(5, 50);
    final int count = settings.dictCount.clamp(5, maxSelect);
    return GlassSurface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        child: Column(
          children: [
            Row(
              children: [
                const Text('本次抽词',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('$count 词',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary,
                    )),
              ],
            ),
            Slider(
              value: count.toDouble(),
              min: 5,
              max: maxSelect.toDouble(),
              divisions: maxSelect > 5 ? maxSelect - 5 : null,
              label: '$count',
              onChanged:
                  _inSession ? null : (v) => settings.setDictCount(v.round()),
            ),
            if (_inSession)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('听写进行中，结束后可调整抽词',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStartButton() {
    return FilledButton.icon(
      onPressed: _inSession ? null : _startDictation,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(60),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      icon: const Icon(Icons.record_voice_over, size: 26),
      label: const Text('开始听写'),
    );
  }

  /// 抽词联动预览：与滑块实时同步，展示本次将抽取的单词
  /// （英文 + 音标 + 释义），默认展开、可一键折叠。
  Widget _buildPreviewCard() {
    final DictationManager m = widget.manager;
    final int maxSelect = m.wordList.length.clamp(5, 50);
    final int count = SettingsScope.of(context).dictCount.clamp(5, maxSelect);
    final List<Word> preview = m.previewBatch(count);
    return GlassSurface(
      borderRadius: BorderRadius.circular(20),
      child: ExpansionTile(
        initiallyExpanded: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        title: Row(
          children: [
            const Icon(Icons.remove_red_eye_outlined, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                preview.isEmpty ? '本次单词预览' : '本次单词预览 · $count 词',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        children: preview.isEmpty
            ? const [
                Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('暂无待学单词，可在设置中重置进度重新开始'),
                ),
              ]
            : [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: preview.length,
                    itemBuilder: (context, i) {
                      final Word w = preview[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(w.word,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  if (w.phonetic.isNotEmpty)
                                    Text(w.phonetic,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 4,
                              child: Text(
                                w.meaning,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
      ),
    );
  }
}
