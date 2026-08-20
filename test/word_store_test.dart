import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_dictation/models/pronunciation_settings.dart';
import 'package:word_dictation/models/word.dart';
import 'package:word_dictation/services/word_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WordStore 持久化', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('学习进度指针存取', () async {
      final store = WordStore();
      expect(await store.loadLearningIndex(), 0);
      await store.saveLearningIndex(25);
      expect(await store.loadLearningIndex(), 25);
    });

    test('已学词库存取', () async {
      final store = WordStore();
      expect(await store.loadLearnedWords(), isEmpty);
      await store.saveLearnedWords([
        const Word(word: 'abandon', meaning: '放弃'),
        const Word(word: 'thank you', meaning: '感谢'),
      ]);
      final loaded = await store.loadLearnedWords();
      expect(loaded, hasLength(2));
      expect(loaded.first.word, 'abandon');
      expect(loaded.last.word, 'thank you');
    });

    test('损坏数据返回空列表', () async {
      final store = WordStore();
      SharedPreferences.setMockInitialValues({'dict_learned_v1': 'not-json'});
      expect(await store.loadLearnedWords(), isEmpty);
    });

    test('词表与词数存取', () async {
      final store = WordStore();
      await store.saveWords([const Word(word: 'a', meaning: '一')]);
      await store.saveCount(20);
      expect(await store.loadWords(), hasLength(1));
      expect(await store.loadCount(), 20);
    });

    test('发音偏好存取', () async {
      final store = WordStore();
      // 默认值
      expect(await store.loadPronunciationSettings(),
          const PronunciationSettings());
      const s = PronunciationSettings(
          accent: Accent.uk, source: PronunciationSource.offline, rate: 0.7);
      await store.savePronunciationSettings(s);
      expect(await store.loadPronunciationSettings(), s);
    });
  });
}
