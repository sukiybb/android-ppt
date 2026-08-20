// 选择题（听音选义）连续作答回归测试：
// 验证「第 1 题答完自动切题后，第 2 题不会跳过作答、瞬间亮出正确答案」。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:word_dictation/app_settings.dart';
import 'package:word_dictation/managers/dictation_manager.dart';
import 'package:word_dictation/models/question.dart';
import 'package:word_dictation/models/word.dart';
import 'package:word_dictation/screens/dictation_screen.dart';
import 'package:word_dictation/services/audio_player_service.dart';
import 'package:word_dictation/services/word_store.dart';

/// 8 个词、释义互不相同 → 每道选义题的 4 个选项都是互不相同的释义
const List<Word> _words = [
  Word(word: 'alpha', meaning: '阿尔法'),
  Word(word: 'beta', meaning: '贝塔'),
  Word(word: 'gamma', meaning: '伽马'),
  Word(word: 'delta', meaning: '德尔塔'),
  Word(word: 'echo', meaning: '回声'),
  Word(word: 'foxtrot', meaning: '狐步'),
  Word(word: 'golf', meaning: '高尔夫'),
  Word(word: 'hotel', meaning: '酒店'),
];

void main() {
  testWidgets('选择题连续作答：反馈只作用于当题，下一题不提前泄露答案',
      (WidgetTester tester) async {
    // 放大测试视口，确保 4 个选项都在屏幕内可点击
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final manager = DictationManager();
    manager.startSession(_words, 8);
    final audio = AudioPlayerService();

    await tester.pumpWidget(SettingsScope(
      notifier: AppSettings(store: WordStore(), audio: audio),
      child: MaterialApp(
        home: DictationScreen(manager: manager, audio: audio),
      ),
    ));
    await tester.pump();

    // ---- 拼写阶段：连续答完 8 道拼写题（每道 1 秒反馈后自动切题） ----
    for (int i = 0; i < 8; i++) {
      final Question q = manager.currentQuestion!;
      expect(q.type, QuestionType.spelling, reason: '第 $i 题应为拼写题');
      await tester.enterText(find.byType(TextField), q.word.word);
      await tester.tap(find.text('确认'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100)); // 自动切题
    }

    // ---- 进入选义阶段 ----
    expect(manager.currentQuestion!.type, QuestionType.multipleChoice);

    // 第 1 道选义题：选对
    final Question q1 = manager.currentQuestion!;
    final String correct1 = q1.options[q1.correctIndex];
    await tester.tap(find.text(correct1));
    await tester.pump(const Duration(milliseconds: 200)); // 反馈窗口内

    // 反馈横幅可见
    expect(find.text('选择正确！'), findsOneWidget);
    // 绿色高亮的是「本道题」的正确答案，而不是下一题的
    expect(_highlightedOptionText(tester), correct1,
        reason: '反馈窗口内应展示刚答的题（q1）的答案，而非提前泄露下一题');

    // 状态机已切到下一题，但屏幕仍停留在当前题，未提前渲染下一题
    final Question q2 = manager.currentQuestion!;
    expect(q2.type, QuestionType.multipleChoice);
    expect(identical(q2, q1), isFalse);

    // 自动切题后：反馈清空、无高亮，下一题可正常作答
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('选择正确！'), findsNothing);
    expect(_highlightedOptionText(tester), isNull,
        reason: '切题后不应残留任何答案高亮');

    // 第 2 道选义题：先答错 → 反馈展示本道题的正确答案
    final Question q3 = manager.currentQuestion!;
    final String wrong3 = q3.options
        .firstWhere((o) => o != q3.options[q3.correctIndex]);
    await tester.tap(find.text(wrong3));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('选择错误'), findsOneWidget);
    expect(find.text('正确答案：${q3.options[q3.correctIndex]}'), findsOneWidget);
    expect(_highlightedOptionText(tester), q3.options[q3.correctIndex],
        reason: '答错后高亮的正确答案应属于本道题（q3）');

    // 自动切题后：第 3 道选义题再答对，全程无状态残留
    await tester.pump(const Duration(milliseconds: 1100));
    final Question q4 = manager.currentQuestion!;
    expect(_highlightedOptionText(tester), isNull);
    await tester.tap(find.text(q4.options[q4.correctIndex]));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('选择正确！'), findsOneWidget);
    expect(_highlightedOptionText(tester), q4.options[q4.correctIndex]);
  });
}

/// 返回当前绿色高亮（带 check_circle 图标）的选项行文本；
/// 无高亮时返回 null。
String? _highlightedOptionText(WidgetTester tester) {
  final Finder matches = find.descendant(
      of: find.byType(InkWell), matching: find.byIcon(Icons.check_circle));
  final List<Element> hits = matches.evaluate().toList();
  if (hits.isEmpty) return null;
  final Finder rowFinder = find.ancestor(
      of: find.byWidget(hits.first.widget), matching: find.byType(InkWell));
  final List<Element> rows = rowFinder.evaluate().toList();
  if (rows.isEmpty) return null;
  final Iterable<String> texts = find
      .descendant(of: find.byWidget(rows.first.widget), matching: find.byType(Text))
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .whereType<String>()
      .toList();
  return texts.isEmpty ? null : texts.last;
}
