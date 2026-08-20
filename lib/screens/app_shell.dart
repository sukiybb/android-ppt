import 'package:flutter/material.dart';

import '../managers/dictation_manager.dart';
import '../services/audio_player_service.dart';
import '../services/word_store.dart';
import '../widgets/app_background.dart';
import '../widgets/glass_bottom_bar.dart';
import 'library_screen.dart';
import 'mistakes_screen.dart';
import 'settings_screen.dart';
import 'study_screen.dart';

/// 应用外壳：底部三 Tab（背词 / 词库 / 错题）+ 全局壁纸背景 + 右上角设置。
class AppShell extends StatefulWidget {
  final DictationManager manager;
  final AudioPlayerService audio;

  const AppShell({super.key, required this.manager, required this.audio});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final WordStore _store = WordStore();
  int _tab = 0;

  static const List<String> _titles = ['背词', '词库', '错题本'];

  @override
  void initState() {
    super.initState();
    _restoreLastSession();
  }

  /// 恢复词表、学习指针、已学词库与错题本
  Future<void> _restoreLastSession() async {
    try {
      final words = await _store.loadWords();
      final int index = await _store.loadLearningIndex(0);
      final learned = await _store.loadLearnedWords();
      final mistakes = await _store.loadMistakes();
      if (!mounted) return;
      if (words != null && words.isNotEmpty) {
        widget.manager.restoreProgress(
            words: words, index: index, learned: learned, mistakes: mistakes);
      } else if (learned.isNotEmpty || mistakes.isNotEmpty) {
        // 无词表但存在历史数据（复习/错题档案）
        widget.manager.restoreProgress(
            words: const [], index: 0, learned: learned, mistakes: mistakes);
      }
    } catch (_) {
      // 持久化数据损坏时保持默认状态
    }
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SettingsScreen(
        manager: widget.manager,
        audio: widget.audio,
        store: _store,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 让背景壁纸铺满全屏（含底部导航栏区域），玻璃底栏悬浮在壁纸之上
      extendBody: true,
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: IndexedStack(
                  index: _tab,
                  children: [
                    StudyScreen(manager: widget.manager, audio: widget.audio),
                    LibraryScreen(
                        manager: widget.manager, audio: widget.audio),
                    MistakesScreen(
                        manager: widget.manager, audio: widget.audio),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: GlassBottomBar(index: _tab, onTap: (i) => setState(() => _tab = i)),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _titles[_tab],
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: '设置',
            iconSize: 26,
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
        ],
      ),
    );
  }
}
