import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'managers/dictation_manager.dart';
import 'screens/app_shell.dart';
import 'services/audio_player_service.dart';
import 'services/word_store.dart';
import 'widgets/app_background.dart' show LensShaderManager;

/// 应用级单例：状态机、音频播放器与全局设置在会话中共享
final DictationManager appManager = DictationManager();
final AudioPlayerService appAudio = AudioPlayerService();
final WordStore appStore = WordStore();
final AppSettings appSettings = AppSettings(store: appStore, audio: appAudio);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appSettings.load();
  // 液态玻璃折射着色器懒加载（失败自动降级，不影响启动）
  LensShaderManager.instance.ensureLoaded();
  runApp(const WordDictationApp());
}

class WordDictationApp extends StatelessWidget {
  const WordDictationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsScope(
      notifier: appSettings,
      child: ListenableBuilder(
        listenable: appSettings,
        builder: (context, _) {
          final bool dark = appSettings.darkGlass;
          return MaterialApp(
            title: '单词听写',
            debugShowCheckedModeBanner: false,
            scrollBehavior: const _NoOverscrollBehavior(),
            theme: dark ? _darkTheme : _lightTheme,
            home: AppShell(manager: appManager, audio: appAudio),
          );
        },
      ),
    );
  }
}

/// 全局滚动行为：去掉 Android 过卷光晕指示器。
/// 修复 Impeller + BackdropFilter 下触顶/触底（Overscroll）时 UI 变黑的问题。
class _NoOverscrollBehavior extends MaterialScrollBehavior {
  const _NoOverscrollBehavior();

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}

final ThemeData _lightTheme = ThemeData(
  useMaterial3: true,
  colorSchemeSeed: const Color(0xFF4F46E5),
  brightness: Brightness.light,
  scaffoldBackgroundColor: Colors.transparent,
);

final ThemeData _darkTheme = ThemeData(
  useMaterial3: true,
  colorSchemeSeed: const Color(0xFF818CF8),
  brightness: Brightness.dark,
  scaffoldBackgroundColor: Colors.transparent,
);
