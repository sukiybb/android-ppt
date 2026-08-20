import 'package:flutter/material.dart';

import 'models/pronunciation_settings.dart';
import 'models/visual_settings.dart';
import 'services/audio_player_service.dart';
import 'services/word_store.dart';

/// 应用级设置控制器：视觉（壁纸/玻璃风格/参数）、发音偏好与听写词数。
/// 任何修改即时持久化到 shared_preferences 并通知全 App——
/// 玻璃组件通过 [SettingsScope] 响应变化，无需手动刷新。
class AppSettings extends ChangeNotifier {
  final WordStore store;
  final AudioPlayerService audio;

  AppSettings({required this.store, required this.audio});

  /// 画面与视觉设置
  VisualSettings visual = const VisualSettings();

  /// 发音偏好
  PronunciationSettings pronunciation = const PronunciationSettings();

  /// 本次抽词量（5~50，持久化）
  int dictCount = 10;

  /// 当前词表来源文件名（持久化）
  String sourceName = '';

  /// 启动时从 shared_preferences 恢复全部设置
  Future<void> load() async {
    visual = await store.loadVisualSettings();
    pronunciation = await store.loadPronunciationSettings();
    dictCount = await store.loadCount(10);
    sourceName = await store.loadSourceName();
    audio.settings = pronunciation;
    notifyListeners();
  }

  void setVisual(VisualSettings v) {
    visual = v;
    store.saveVisualSettings(v);
    notifyListeners();
  }

  void setPronunciation(PronunciationSettings p) {
    pronunciation = p;
    audio.settings = p;
    store.savePronunciationSettings(p);
    notifyListeners();
  }

  void setDictCount(int n) {
    dictCount = n;
    store.saveCount(n);
    notifyListeners();
  }

  void setSourceName(String name) {
    sourceName = name;
    store.saveSourceName(name);
    notifyListeners();
  }

  /// 当前遮罩是否为深色（同时驱动 App 明暗主题）
  bool get darkGlass => visual.tintTone == GlassTintTone.dark;
}

/// 通过 InheritedNotifier 把 [AppSettings] 暴露给任意深度的玻璃组件。
/// 必须包在 MaterialApp 外层，推入的路由（设置页、听写页等）才能读到。
class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({
    super.key,
    required AppSettings super.notifier,
    required super.child,
  });

  static AppSettings of(BuildContext context) {
    final SettingsScope? scope =
        context.dependOnInheritedWidgetOfExactType<SettingsScope>();
    assert(scope != null, 'SettingsScope 未挂载，请在 MaterialApp 外层包一层 SettingsScope');
    final AppSettings? notifier = scope?.notifier;
    assert(notifier != null, 'SettingsScope 未提供 AppSettings');
    return notifier!;
  }
}
