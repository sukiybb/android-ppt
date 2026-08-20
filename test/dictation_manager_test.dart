import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:word_dictation/managers/dictation_manager.dart';
import 'package:word_dictation/models/question.dart';
import 'package:word_dictation/models/word.dart';

List<Word> makeWords(int n) =>
    List.generate(n, (i) => Word(word: 'word$i', meaning: '释义$i'));

/// 全部答对直至本轮结束（拼写题输入正确拼写，选义题点正确选项）
void answerAllCorrect(DictationManager m) {
  while (m.currentQuestion != null) {
    final q = m.currentQuestion!;
    if (q.type == QuestionType.spelling) {
      m.submitSpelling(q.word.word);
    } else {
      m.submitChoice(q.correctIndex);
    }
  }
}

/// 全部答错直至本轮结束
void answerAllWrong(DictationManager m) {
  while (m.currentQuestion != null) {
    final q = m.currentQuestion!;
    if (q.type == QuestionType.spelling) {
      m.submitSpelling('WRONG');
    } else {
      // 选一个必定错误的选项（选项互异且长度>=2）
      m.submitChoice((q.correctIndex + 1) % q.options.length);
    }
  }
}

void main() {
  group('DictationManager 状态机', () {
    test('全对 → 直接 finished（2N 题）', () {
      final m = DictationManager(random: Random(1));
      m.startSession(makeWords(10), 10);
      expect(m.status, DictationStatus.active);
      expect(m.totalInRound, 20); // 2N 题
      expect(m.roundNumber, 1);

      answerAllCorrect(m);
      expect(m.status, DictationStatus.finished);
      expect(m.history, hasLength(1));
      expect(m.history.first.allCorrect, isTrue);
      expect(m.history.first.accuracy, 1.0);
    });

    test('有错词 → review → 错题重测 2×错词数 → 全对后 finished', () {
      final m = DictationManager(random: Random(2));
      m.startSession(makeWords(5), 5);

      // 拼写阶段前两题答错（两个不同单词）
      m.submitSpelling('WRONG');
      m.submitSpelling('WRONG');
      // 其余全部答对
      while (m.currentQuestion != null) {
        final q = m.currentQuestion!;
        if (q.type == QuestionType.spelling) {
          m.submitSpelling(q.word.word);
        } else {
          m.submitChoice(q.correctIndex);
        }
      }
      expect(m.status, DictationStatus.review);
      expect(m.wrongWords, hasLength(2));

      // 错题重测：2 × 2 = 4 题
      m.startReviewRound();
      expect(m.status, DictationStatus.active);
      expect(m.isReviewRound, isTrue);
      expect(m.roundNumber, 2);
      expect(m.totalInRound, 4);

      answerAllCorrect(m);
      expect(m.status, DictationStatus.finished);
      expect(m.history, hasLength(2));
      expect(m.history.last.allCorrect, isTrue);
    });

    test('重听仍错 → 继续留在错题循环', () {
      final m = DictationManager(random: Random(3));
      m.startSession(makeWords(3), 3);
      answerAllWrong(m);
      expect(m.status, DictationStatus.review);
      expect(m.wrongWords, hasLength(3));

      m.startReviewRound();
      expect(m.totalInRound, 6); // 3 词 × 2
      answerAllWrong(m);
      expect(m.status, DictationStatus.review);
      expect(m.wrongWords, hasLength(3));
      expect(m.roundNumber, 2);

      m.startReviewRound();
      expect(m.roundNumber, 3);
      answerAllCorrect(m);
      expect(m.status, DictationStatus.finished);
    });

    test('抽词数量限制在词表长度内', () {
      final m = DictationManager(random: Random(4));
      m.startSession(makeWords(5), 100);
      expect(m.targetCount, 5);
      expect(m.totalInRound, 10);
    });

    test('拼写比对：忽略大小写与首尾标点', () {
      final m = DictationManager(random: Random(5));
      m.startSession([Word(word: "Don't", meaning: '不要')], 1);
      expect(m.currentQuestion!.type, QuestionType.spelling);
      expect(m.submitSpelling("don't").correct, isTrue);
      answerAllCorrect(m);
      expect(m.status, DictationStatus.finished);
    });

    test('跳过记为错误', () {
      final m = DictationManager(random: Random(6));
      m.startSession(makeWords(2), 2);
      m.skipCurrent();
      expect(m.wrongWords, hasLength(1));
      expect(m.currentPosition, 2);
    });

    test('restartSession 重置轮次（同一批重新生成混合题）', () {
      final m = DictationManager(random: Random(7));
      m.startSession(makeWords(4), 4);
      final batch = m.currentBatch;
      answerAllWrong(m);
      expect(m.status, DictationStatus.review);
      m.restartSession();
      expect(m.status, DictationStatus.active);
      expect(m.roundNumber, 1);
      expect(m.history, isEmpty);
      expect(m.currentBatch, batch);
    });

    // ---------- 两阶段混合题目生成 ----------

    test('2N 题生成：前 N 拼写、后 N 选义，每个单词恰好出现两次', () {
      final m = DictationManager(random: Random(42));
      m.startSession(makeWords(10), 10);
      expect(m.totalInRound, 20);

      final qs = m.currentRoundQuestions;
      expect(qs.sublist(0, 10).every((q) => q.type == QuestionType.spelling),
          isTrue);
      expect(
          qs.sublist(10, 20)
              .every((q) => q.type == QuestionType.multipleChoice),
          isTrue);

      // 每个单词恰好出现两次（拼写 1 次 + 选义 1 次）
      final Map<String, int> counts = {};
      for (final q in qs) {
        counts[q.word.word] = (counts[q.word.word] ?? 0) + 1;
      }
      expect(counts.length, 10);
      expect(counts.values.every((c) => c == 2), isTrue);
    });

    test('两阶段顺序为两次独立乱序（拼写与选义顺序不同）', () {
      final m = DictationManager(random: Random(123));
      m.startSession(makeWords(10), 10);
      final qs = m.currentRoundQuestions;
      final spellOrder = qs.sublist(0, 10).map((q) => q.word.word).toList();
      final choiceOrder =
          qs.sublist(10, 20).map((q) => q.word.word).toList();
      expect(spellOrder.toSet(), makeWords(10).map((w) => w.word).toSet());
      expect(choiceOrder.toSet(), makeWords(10).map((w) => w.word).toSet());
      expect(spellOrder, isNot(equals(choiceOrder)));
    });

    test('选义题选项：4 个互异选项，含正确释义且 correctIndex 指向它', () {
      final m = DictationManager(random: Random(8));
      m.startSession(makeWords(10), 10);
      for (final q in m.currentRoundQuestions
          .where((q) => q.type == QuestionType.multipleChoice)) {
        expect(q.options.length, 4);
        expect(q.options.toSet().length, 4, reason: '选项必须互异');
        expect(q.options[q.correctIndex], q.word.meaning);
        expect(q.correctIndex, inInclusiveRange(0, 3));
      }
    });

    test('干扰项来自本轮单词释义（排除正确项）', () {
      final m = DictationManager(random: Random(9));
      final words = makeWords(10);
      m.startSession(words, 10);
      final meanings = words.map((w) => w.meaning).toSet();
      for (final q in m.currentRoundQuestions
          .where((q) => q.type == QuestionType.multipleChoice)) {
        for (final o in q.options) {
          expect(meanings.contains(o), isTrue,
              reason: '干扰项应来自本轮单词释义');
        }
      }
    });

    test('批次不足 4 词时，从全局词库补齐干扰项', () {
      final all = makeWords(30);
      final m = DictationManager(random: Random(10));
      // 词表 30 词，每批仅 2 词 → 干扰项需从全局词库补齐
      m.startSession(all, 2);
      expect(m.totalInRound, 4);
      final allMeanings = all.map((w) => w.meaning).toSet();
      for (final q in m.currentRoundQuestions
          .where((q) => q.type == QuestionType.multipleChoice)) {
        expect(q.options.length, 4);
        expect(q.options.toSet().length, 4);
        for (final o in q.options) {
          expect(allMeanings.contains(o), isTrue);
        }
      }
    });

    test('错词按单词去重：拼写与选义同词答错只计一次', () {
      final m = DictationManager(random: Random(11));
      m.startSession(makeWords(10), 10);
      // 目标词：第一道拼写题的词
      final String target = m.currentRoundQuestions[0].word.word;
      m.submitSpelling('WRONG'); // 拼写答错
      // 拼写阶段其余全对
      while (m.currentQuestion != null &&
          m.currentQuestion!.type == QuestionType.spelling) {
        m.submitSpelling(m.currentQuestion!.word.word);
      }
      // 选义阶段：目标词答错，其余答对
      while (m.currentQuestion != null) {
        final q = m.currentQuestion!;
        if (q.word.word == target) {
          m.submitChoice((q.correctIndex + 1) % q.options.length);
        } else {
          m.submitChoice(q.correctIndex);
        }
      }
      expect(m.status, DictationStatus.review);
      expect(m.wrongWords, hasLength(1), reason: '同词跨阶段只算一个错词');
      expect(m.wrongWords.first.word, target);
    });

    test('混合错题重测：仅错词、双倍题量，全对后通关', () {
      final m = DictationManager(random: Random(12));
      m.startSession(makeWords(10), 10);
      for (int i = 0; i < 3; i++) {
        m.submitSpelling('WRONG'); // 前 3 道拼写题答错（3 个不同词）
      }
      while (m.currentQuestion != null) {
        final q = m.currentQuestion!;
        if (q.type == QuestionType.spelling) {
          m.submitSpelling(q.word.word);
        } else {
          m.submitChoice(q.correctIndex);
        }
      }
      expect(m.status, DictationStatus.review);
      expect(m.wrongWords, hasLength(3));

      m.startReviewRound();
      expect(m.totalInRound, 6); // 3 词 × 2 题
      answerAllCorrect(m);
      expect(m.status, DictationStatus.finished);
    });

    // ---------- 顺序分批抽词 ----------

    test('保持词表原序，批内乱序', () {
      final m = DictationManager(random: Random(42));
      final words = makeWords(10);
      m.startSession(words, 10);
      // 本批保持 PDF 原序
      expect(m.currentBatch.map((w) => w.word).toList(),
          words.map((w) => w.word).toList());
      // 拼写阶段顺序是本批的乱序（集合相同）
      final spellOrder = m.currentRoundQuestions
          .sublist(0, 10)
          .map((q) => q.word.word)
          .toList();
      expect(spellOrder.toSet(), words.map((w) => w.word).toSet());
      expect(spellOrder.length, 10);
    });

    test('顺序分批推进：0-9 → 10-19 → 剩余 5 个，整本完成重置', () {
      final m = DictationManager(random: Random(1));
      final all = makeWords(25);
      m.startSession(all, 10);

      expect(m.totalInRound, 20);
      expect(m.currentBatch.map((w) => w.word).toList(),
          all.sublist(0, 10).map((w) => w.word).toList());
      expect(m.batchNumber, 1);
      answerAllCorrect(m);
      expect(m.status, DictationStatus.finished);
      expect(m.learningIndex, 10);
      expect(m.bookCompleted, isFalse);
      expect(m.learnedWords.length, 10);

      m.startNextBatch();
      expect(m.totalInRound, 20);
      expect(m.batchNumber, 2);
      expect(m.currentBatch.map((w) => w.word).toList(),
          all.sublist(10, 20).map((w) => w.word).toList());
      answerAllCorrect(m);
      expect(m.learningIndex, 20);
      expect(m.learnedWords.length, 20);

      m.startNextBatch();
      expect(m.totalInRound, 10); // 剩余 5 词 × 2
      expect(m.currentBatch.map((w) => w.word).toList(),
          all.sublist(20, 25).map((w) => w.word).toList());
      answerAllCorrect(m);
      expect(m.bookCompleted, isTrue);
      expect(m.learningIndex, 0);
      expect(m.learnedWords.length, 25);
    });

    test('通关批次按 Word 入库：20 题只入 10 个单词，绝不重复', () {
      final m = DictationManager(random: Random(13));
      m.startSession(makeWords(10), 10);
      answerAllCorrect(m); // 答了 20 道题
      expect(m.learnedWords.length, 10); // 关键约束：不是 20
      expect(m.learnedWords.map((w) => w.word).toSet().length, 10);
    });

    test('通关批次自动标记已学，再来一轮不重复', () {
      final m = DictationManager(random: Random(14));
      m.startSession(makeWords(3), 2);
      answerAllCorrect(m);
      expect(m.learnedWords.length, 2);
      expect(m.learningIndex, 2);
      expect(m.bookCompleted, isFalse);

      m.restartSession();
      expect(m.totalInRound, 4);
      answerAllCorrect(m);
      expect(m.learnedWords.length, 2);
      expect(m.learningIndex, 2);
      expect(m.bookCompleted, isFalse);
    });

    test('整本完成：最后一批通关后 bookCompleted，无未学单词可抽，restartBook 清空重学', () {
      final m = DictationManager(random: Random(15));
      m.startSession(makeWords(3), 2);
      answerAllCorrect(m);
      m.startNextBatch();
      expect(m.totalInRound, 2); // 剩余 1 词 × 2
      answerAllCorrect(m);
      expect(m.bookCompleted, isTrue);
      expect(m.learningIndex, 0);
      expect(m.learnedWords.length, 3);

      // 全部已学 → 无未学单词可抽（不再重复抽已学单词）
      m.startNextBatch();
      expect(m.bookCompleted, isTrue);
      expect(m.status, DictationStatus.idle);
      expect(m.currentQuestion, isNull);
      expect(m.totalInRound, 0);

      // 整本重新开始：清空已学与指针后从第 1 词再学
      m.restartBook();
      expect(m.batchNumber, 1);
      expect(m.totalInRound, 4);
      expect(m.learnedWords, isEmpty);
      expect(m.learningIndex, 0);
      expect(m.status, DictationStatus.active);
    });

    // ---------- 复习模式 ----------

    test('复习模式：限量取词 + 错词循环 + 不推进学习进度', () {
      final m = DictationManager(random: Random(16));
      m.startSession(makeWords(12), 5);
      answerAllCorrect(m);
      m.startNextBatch();
      answerAllCorrect(m);
      expect(m.learnedWords.length, 10);
      expect(m.learningIndex, 10);
      expect(m.bookCompleted, isFalse);

      m.startReviewSession(m.learnedWords, limit: 6);
      expect(m.isReviewMode, isTrue);
      expect(m.totalInRound, 12); // 6 词 × 2

      answerAllWrong(m);
      expect(m.status, DictationStatus.review);
      m.startReviewRound();
      answerAllCorrect(m);
      expect(m.status, DictationStatus.finished);
      expect(m.learnedWords.length, 10); // 复习不新增
      expect(m.learningIndex, 10); // 复习不推进
    });

    test('复习模式：全部复习无上限', () {
      final m = DictationManager(random: Random(17));
      m.startSession(makeWords(12), 5);
      answerAllCorrect(m);
      m.startNextBatch();
      answerAllCorrect(m);
      expect(m.learnedWords.length, 10);

      m.startReviewSession(m.learnedWords);
      expect(m.totalInRound, 20);
      answerAllCorrect(m);
      expect(m.status, DictationStatus.finished);
      expect(m.learnedWords.length, 10);
    });

    test('已学词库去重（忽略大小写）', () {
      final m = DictationManager(random: Random(18));
      m.startSession([Word(word: 'Apple', meaning: '苹果')], 1);
      answerAllCorrect(m);
      m.restartSession();
      answerAllCorrect(m);
      expect(m.learnedWords, hasLength(1));
      expect(m.learnedWords.first.word, 'Apple');
    });

    // ---------- Bug 回归：抽词去重 / 退出取消 / 重置进度 ----------

    test('抽词去重：已学单词不再被抽中，仅从剩余未学单词取前 N 个', () {
      final m = DictationManager(random: Random(60));
      final all = makeWords(10);
      m.startSession(all, 4);
      answerAllCorrect(m); // 学会前 4 个
      expect(m.learnedWords.length, 4);

      m.startSession(all, 4); // 再次开始听写
      final batch = m.currentBatch.map((w) => w.word).toList();
      expect(batch, all.sublist(4, 8).map((w) => w.word).toList(),
          reason: '应从剩余未学单词中按原序截取前 N 个');
      for (final w in m.currentBatch) {
        expect(m.learnedWords.any((x) => x.word == w.word), isFalse,
            reason: '禁止重复抽到已学单词');
      }
    });

    test('cancelSession 销毁题目队列并回到 idle（进度保留）', () {
      final m = DictationManager(random: Random(61));
      m.startSession(makeWords(5), 5);
      expect(m.status, DictationStatus.active);
      expect(m.currentQuestion, isNotNull);

      m.cancelSession();
      expect(m.status, DictationStatus.idle);
      expect(m.currentQuestion, isNull);
      expect(m.totalInRound, 0);
      expect(m.history, isEmpty);
      expect(m.learningIndex, 0);
      expect(m.learnedWords, isEmpty);

      // 取消后可重新开始
      m.startSession(makeWords(5), 5);
      expect(m.status, DictationStatus.active);
      expect(m.totalInRound, 10);
    });

    test('resetProgress 清空进度与已学词库（严格保留错题本）', () {
      final m = DictationManager(random: Random(62));
      m.startSession(makeWords(5), 5);
      answerAllCorrect(m);
      expect(m.learnedWords.length, 5);
      expect(m.bookCompleted, isTrue);

      // 手动收藏一个生词 → 错题本有记录
      expect(m.toggleMistake(makeWords(5).first), isTrue);
      expect(m.mistakes, hasLength(1));

      m.resetProgress();
      expect(m.learningIndex, 0);
      expect(m.learnedWords, isEmpty);
      expect(m.bookCompleted, isFalse);
      expect(m.status, DictationStatus.idle);
      expect(m.wordList.length, 5, reason: '词表保留');
      expect(m.mistakes, hasLength(1), reason: '重置学习进度严格保留错题本');
    });

    // ---------- 错题本手动收藏模式 ----------

    test('答错不再自动写入错题本（仅本轮错词循环保留）', () {
      final m = DictationManager(random: Random(63));
      m.startSession(makeWords(5), 5);
      answerAllWrong(m);
      expect(m.status, DictationStatus.review);
      expect(m.wrongWords, isNotEmpty, reason: '本轮错词循环逻辑保留');
      expect(m.mistakes, isEmpty, reason: '答错不再自动写入全局错题本');
    });

    test('toggleMistake 手动收藏/取消收藏', () {
      final m = DictationManager(random: Random(64));
      final Word w = makeWords(1).first;
      expect(m.isMistake(w), isFalse);

      expect(m.toggleMistake(w), isTrue);
      expect(m.isMistake(w), isTrue);
      expect(m.mistakes, hasLength(1));
      expect(m.mistakes.first.word.word, w.word);

      expect(m.toggleMistake(w), isFalse);
      expect(m.isMistake(w), isFalse);
      expect(m.mistakes, isEmpty);
    });

    test('clearMistakes 清空错题本（不影响学习进度）', () {
      final m = DictationManager(random: Random(65));
      m.startSession(makeWords(3), 3);
      answerAllCorrect(m);
      expect(m.learnedWords.length, 3);

      m.toggleMistake(makeWords(3)[0]);
      m.toggleMistake(makeWords(3)[1]);
      expect(m.mistakes, hasLength(2));

      m.clearMistakes();
      expect(m.mistakes, isEmpty);
      expect(m.learnedWords.length, 3, reason: '清空错题本不影响已学词库');
      expect(m.learningIndex, 0);
    });

    test('previewBatch 与正式抽词严格一致（过滤已学、按原序取前 N）', () {
      final m = DictationManager(random: Random(66));
      final all = makeWords(12);
      m.startSession(all, 5);
      answerAllCorrect(m); // 学会前 5 个
      expect(m.learnedWords.length, 5);

      final List<Word> preview = m.previewBatch(5);
      expect(preview, hasLength(5));
      expect(preview.map((w) => w.word).toList(),
          all.sublist(5, 10).map((w) => w.word).toList(),
          reason: '预览应从剩余未学单词中取前 N 个');

      // 与真实开始听写的批次一致
      m.startSession(all, 5);
      expect(m.currentBatch.map((w) => w.word).toList(),
          preview.map((w) => w.word).toList(),
          reason: '预览列表必须与进入听写的单词列表一致');
    });
  });
}
