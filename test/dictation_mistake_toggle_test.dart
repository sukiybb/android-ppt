// 听写页「加入错题本（手动收藏）」按钮交互测试：
// 点击收藏 → 高亮 + 微提示 + 即时持久化；再次点击 → 取消收藏并移除。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:word_dictation/app_settings.dart';
import 'package:word_dictation/managers/dictation_manager.dart';
import 'package:word_dictation/models/word.dart';
import 'package:word_dictation/screens/dictation_screen.dart';
import 'package:word_dictation/services/audio_player_service.dart';
import 'package:word_dictation/services/word_store.dart';

void main() {
  testWidgets('听写页收藏按钮：点击加入 / 再次点击取消，并即时持久化',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    const Word word = Word(word: 'alpha', meaning: '阿尔法');
    final manager = DictationManager();
    manager.startSession(const [word], 1);
    final audio = AudioPlayerService();

    await tester.pumpWidget(SettingsScope(
      notifier: AppSettings(store: WordStore(), audio: audio),
      child: MaterialApp(
        home: DictationScreen(manager: manager, audio: audio),
      ),
    ));
    await tester.pump();

    // 初始未收藏：空心书签图标
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
    expect(manager.isMistake(word), isFalse);

    // 点击 → 收藏：实心高亮 + 微提示 + 即时持久化
    await tester.tap(find.byIcon(Icons.bookmark_border));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byIcon(Icons.bookmark), findsOneWidget);
    expect(manager.isMistake(word), isTrue);
    expect(manager.mistakes, hasLength(1));
    expect(find.text('已加入错题本'), findsOneWidget);

    final List stored = await WordStore().loadMistakes();
    expect(stored, hasLength(1), reason: '收藏后已写入 SharedPreferences');

    // 确定性收起第一条提示，避免 SnackBar 队列阻塞第二条
    final ScaffoldMessengerState messenger =
        tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger));
    messenger.hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // 再次点击 → 取消收藏：回到空心 + 移除提示 + 持久化清空
    await tester.tap(find.byIcon(Icons.bookmark));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
    expect(manager.isMistake(word), isFalse);
    expect(manager.mistakes, isEmpty);
    expect(find.text('已从错题本移除'), findsOneWidget);

    final List stored2 = await WordStore().loadMistakes();
    expect(stored2, isEmpty, reason: '取消收藏后已从 SharedPreferences 移除');
  });
}
