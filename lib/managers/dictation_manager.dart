import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/mistake_entry.dart';
import '../models/question.dart';
import '../models/word.dart';

/// 听写流程状态机：
/// - [idle]      未开始
/// - [active]    某轮听写进行中（第 1 轮或错题重听轮）
/// - [review]    本轮结束且存在错误，等待用户确认开始错题重听
/// - [finished]  全部单词正确过关
enum DictationStatus { idle, active, review, finished }

/// 一轮练习的结果（两阶段混合：拼写 N 题 + 选义 N 题 = 2N 题）。
/// 错词按 **Word 去重**；统计按题计算。
class RoundResult {
  final int round;
  final List<Question> questions;
  final List<QuestionAttempt> attempts;
  final List<Word> wrongWords; // 按单词去重

  const RoundResult({
    required this.round,
    required this.questions,
    required this.attempts,
    required this.wrongWords,
  });

  int get total => questions.length;
  int get correctCount => attempts.where((a) => a.correct).length;
  int get wrongCount => attempts.length - correctCount;
  double get accuracy => total == 0 ? 0 : correctCount / total;
  bool get allCorrect => wrongWords.isEmpty;
}

/// 听写状态机 Manager。
///
/// ## 两阶段混合练习（每批 N 个单词 → 2N 道题）
/// - 第一阶段：拼写听写 —— 批内第一次乱序，逐词输入拼写；
/// - 第二阶段：听音选义 —— 批内**第二次独立乱序**，朗读单词后四选一中文释义；
/// - 干扰项：优先取本轮 N 词的释义，不足 3 个时从全局词库补齐，选项乱序排布。
///
/// ## 错题循环（按 Word 去重）
/// - 任一阶段答错均记为单词未掌握，加入 [wrongWords]（按单词去重）；
/// - 2N 题结束后有错词则进入错题重测：仅对错词重新生成 2×|错词| 道混合题，
///   直到全部单词过关。
///
/// ## 数据约束
/// - 2N 道题底层对应 N 个 Word 实体；通关批次按 **Word** 存入已学词库，
///   严禁按题目入库（不会出现 20 个条目）。
class DictationManager extends ChangeNotifier {
  final Random _random;

  DictationStatus status = DictationStatus.idle;

  /// 完整词表（保持 PDF 原序）
  List<Word> wordList = const [];

  /// 学习进度指针：下一批次的起始索引（持久化于 shared_preferences）
  int learningIndex = 0;

  /// 每批听写词数
  int targetCount = 10;

  /// 当前会话是否为复习模式
  bool isReviewMode = false;

  /// 整本词表是否已完成（最后一个不足 N 的批次通关后置位，指针已重置）
  bool bookCompleted = false;

  /// 已学单词（通关批次按 Word 自动加入，保持学习顺序；持久化）
  final List<Word> learnedWords = [];

  /// 错题本（按 Word 去重、累计答错次数；持久化，供「错题本」页使用）
  final List<MistakeEntry> mistakes = [];

  /// 当前轮次编号（1 起）
  int roundNumber = 0;

  /// 已完成轮次的历史记录（当前会话内）
  final List<RoundResult> history = [];

  List<Word> _batchWords = const [];
  List<Question> _questions = const [];
  int _questionIndex = 0;
  final List<QuestionAttempt> _roundAttempts = [];
  List<Word> _wrongWords = [];
  bool _advanceOnPass = false; // 本批通关后是否推进进度并标记已学

  DictationManager({Random? random}) : _random = random ?? Random();

  // ---------- 对外只读状态 ----------

  /// 当前题目（队列未耗尽时）
  Question? get currentQuestion =>
      _questionIndex < _questions.length ? _questions[_questionIndex] : null;

  /// 当前题目对应的单词
  Word? get currentWord => currentQuestion?.word;

  /// 当前是第几题（1 起）
  int get currentPosition => _questionIndex + 1;

  /// 本轮总题数（2N）
  int get totalInRound => _questions.length;

  /// 本轮已答题数
  int get answeredInRound => _questionIndex;

  /// 本轮拼写错误的单词（按单词去重）
  List<Word> get wrongWords => List.unmodifiable(_wrongWords);

  /// 本批单词（原始顺序，未打乱）
  List<Word> get currentBatch => List.unmodifiable(_batchWords);

  /// 本轮全部题目（用于测试与展示）
  List<Question> get currentRoundQuestions => List.unmodifiable(_questions);

  /// 本轮是否错题重听轮
  bool get isReviewRound => roundNumber > 1;

  /// 最近一轮结果
  RoundResult? get lastRoundResult =>
      history.isEmpty ? null : history.last;

  /// 本会话累计未掌握单词数（按轮次去重后累计）
  int get totalWrongCount =>
      history.fold(0, (sum, r) => sum + r.wrongWords.length);

  /// 当前批号（学习模式，从 1 起）
  int get batchNumber =>
      wordList.isEmpty ? 1 : (learningIndex ~/ max(targetCount, 1)) + 1;

  /// 已学词库中属于当前词表的词数（用于进度展示）
  int get learnedInCurrentList {
    final Set<String> keys =
        wordList.map((w) => w.word.toLowerCase()).toSet();
    return learnedWords
        .where((w) => keys.contains(w.word.toLowerCase()))
        .length;
  }

  /// 错题本中的单词（用于专项重听）
  List<Word> get mistakeWords => mistakes.map((e) => e.word).toList();

  /// 当前词表中尚未掌握的单词（保持词表原序）——抽词只从这里取
  List<Word> get unlearnedWords =>
      wordList.where((w) => !_isLearned(w)).toList();

  /// 与 [_beginBatch] 完全一致的抽词预览：
  /// 从「未学单词」中按原序截取前 [count] 个，供开始前预览。
  List<Word> previewBatch(int count) {
    if (wordList.isEmpty) return const [];
    final int n = count.clamp(1, wordList.length).toInt();
    return unlearnedWords.take(n).toList();
  }

  /// 是否已掌握（忽略大小写）
  bool _isLearned(Word w) =>
      learnedWords.any((x) => x.word.toLowerCase() == w.word.toLowerCase());

  // ---------- 流程控制 ----------

  /// 启动时恢复持久化状态（词表、学习指针、已学词库、错题本）
  void restoreProgress(
      {required List<Word> words,
      required int index,
      required List<Word> learned,
      List<MistakeEntry> mistakes = const []}) {
    wordList = List.of(words);
    learningIndex = index.clamp(0, wordList.isEmpty ? 0 : wordList.length);
    learnedWords
      ..clear()
      ..addAll(learned);
    this.mistakes
      ..clear()
      ..addAll(mistakes);
    notifyListeners();
  }

  /// 学习模式：按 [learningIndex] 顺序截取下一批（`[index, index+N)`），
  /// 生成两阶段混合题目（2N 题）后开始。
  void startSession(List<Word> words, int count) {
    if (words.isEmpty) return;
    wordList = List.of(words);
    targetCount = count.clamp(1, wordList.length).toInt();
    bookCompleted = false;
    isReviewMode = false;
    _beginBatch(advanceOnPass: true);
  }

  /// 学习模式：继续下一批（进度指针已推进时调用；整本完成后从头开始）
  void startNextBatch() {
    if (wordList.isEmpty) return;
    bookCompleted = false;
    isReviewMode = false;
    _beginBatch(advanceOnPass: true);
  }

  /// 复习模式：从已学词库取 [limit] 个（null 或超限 = 全部），
  /// 同样生成两阶段混合题目。不推进学习进度、不重复标记已学。
  void startReviewSession(List<Word> source, {int? limit}) {
    if (source.isEmpty) return;
    isReviewMode = true;
    bookCompleted = false;
    final List<Word> pool = (limit == null || limit >= source.length)
        ? List.of(source)
        : source.sublist(0, limit);
    _batchWords = List.of(pool);
    history.clear();
    _advanceOnPass = false;
    _startRound(_buildMixedQuestions(pool), roundNumber: 1);
  }

  /// 再来一轮：对同一批（或同一复习池）重新生成两阶段混合题，
  /// 不重复推进进度、不重复标记已学。
  void restartSession() {
    if (_batchWords.isEmpty) return;
    history.clear();
    _advanceOnPass = false;
    _startRound(_buildMixedQuestions(_batchWords), roundNumber: 1);
  }

  /// 错题重测：仅对错词（按单词去重）重新生成 2×|错词| 道混合题
  void startReviewRound() {
    if (_wrongWords.isEmpty) {
      status = DictationStatus.finished;
      notifyListeners();
      return;
    }
    _startRound(_buildMixedQuestions(_wrongWords), roundNumber: roundNumber + 1);
  }

  /// 错题专项重听：对错题本全部错词生成两阶段混合题（含错题循环）
  void startMistakeReview() {
    if (mistakes.isEmpty) return;
    startReviewSession(mistakeWords);
  }

  /// 取消当前会话：销毁题目队列并切回 idle（进度/已学/错题均保留）
  void cancelSession() {
    status = DictationStatus.idle;
    roundNumber = 0;
    _batchWords = const [];
    _questions = const [];
    _questionIndex = 0;
    _roundAttempts.clear();
    _wrongWords = [];
    _advanceOnPass = false;
    isReviewMode = false;
    history.clear();
    notifyListeners();
  }

  /// 重置学习进度与已学词库（保留词表与错题本），从第 1 词重新开始。
  /// 调用方需同步持久化 learning_index 与 learned_words。
  void resetProgress() {
    learningIndex = 0;
    bookCompleted = false;
    learnedWords.clear();
    status = DictationStatus.idle;
    roundNumber = 0;
    _batchWords = const [];
    _questions = const [];
    _questionIndex = 0;
    _roundAttempts.clear();
    _wrongWords = [];
    _advanceOnPass = false;
    isReviewMode = false;
    history.clear();
    notifyListeners();
  }

  /// 整本重新开始：清空已学与指针后，从第 1 词开始新会话。
  /// 调用方需同步持久化 learning_index 与 learned_words。
  void restartBook({int? count}) {
    final List<Word> words = List.of(wordList);
    final int n = count ?? targetCount;
    resetProgress();
    startSession(words, n);
  }

  /// 重置全部状态（含已学词库）
  void reset() {
    status = DictationStatus.idle;
    wordList = const [];
    learningIndex = 0;
    isReviewMode = false;
    bookCompleted = false;
    roundNumber = 0;
    _batchWords = const [];
    _questions = const [];
    _questionIndex = 0;
    _roundAttempts.clear();
    _wrongWords = [];
    _advanceOnPass = false;
    history.clear();
    learnedWords.clear();
    notifyListeners();
  }

  // ---------- 作答 ----------

  /// 拼写题作答：提交当前单词的拼写。
  QuestionAttempt submitSpelling(String rawInput) {
    final Question? q = currentQuestion;
    if (q == null) throw StateError('当前没有待作答题目');
    if (q.type != QuestionType.spelling) {
      throw StateError('当前题目不是拼写题，请用 submitChoice');
    }
    final String input = rawInput.trim();
    final bool correct = _isSpellingEqual(input, q.word.word);
    return _recordAttempt(
      correct: correct,
      input: input.isEmpty ? '（未作答）' : input,
    );
  }

  /// 选义题作答：点击第 [choiceIndex] 个选项（-1 表示跳过）。
  QuestionAttempt submitChoice(int choiceIndex) {
    final Question? q = currentQuestion;
    if (q == null) throw StateError('当前没有待作答题目');
    if (q.type != QuestionType.multipleChoice) {
      throw StateError('当前题目不是选义题，请用 submitSpelling');
    }
    final bool correct = choiceIndex == q.correctIndex;
    return _recordAttempt(correct: correct, choiceIndex: choiceIndex);
  }

  /// 跳过当前题目（记为错误）
  QuestionAttempt skipCurrent() {
    final Question? q = currentQuestion;
    if (q == null) throw StateError('当前没有待作答题目');
    if (q.type == QuestionType.spelling) return submitSpelling('');
    return submitChoice(-1);
  }

  // ---------- 内部 ----------

  QuestionAttempt _recordAttempt(
      {required bool correct, String? input, int? choiceIndex}) {
    final Question q = currentQuestion!;
    final QuestionAttempt attempt = QuestionAttempt(
      question: q,
      correct: correct,
      round: roundNumber,
      input: input,
      choiceIndex: choiceIndex,
    );
    _roundAttempts.add(attempt);
    if (!correct) {
      _recordWrong(q.word);
    }
    _questionIndex++;

    if (_questionIndex >= _questions.length) {
      _finishRound();
    }
    notifyListeners();
    return attempt;
  }

  /// 本轮错词按单词去重（仅供本轮内错题循环使用；
  /// 不再自动写入全局错题本——错题本改为手动收藏模式）
  void _recordWrong(Word word) {
    if (!_wrongWords
        .any((w) => w.word.toLowerCase() == word.word.toLowerCase())) {
      _wrongWords.add(word);
    }
  }

  /// 手动收藏/取消收藏生词（错题本）。
  /// 返回 true = 已加入，false = 已移除（再次点击取消收藏）。
  bool toggleMistake(Word word) {
    final int i = mistakes.indexWhere(
        (e) => e.word.word.toLowerCase() == word.word.toLowerCase());
    if (i >= 0) {
      mistakes.removeAt(i);
      notifyListeners();
      return false;
    }
    mistakes.add(
        MistakeEntry(word: word, count: 1, lastWrongAt: DateTime.now()));
    notifyListeners();
    return true;
  }

  /// 当前单词是否已在错题本（用于收藏按钮高亮）
  bool isMistake(Word word) =>
      mistakes.any((e) => e.word.word.toLowerCase() == word.word.toLowerCase());

  /// 清空错题本（手动清空；调用方需同步持久化）
  void clearMistakes() {
    mistakes.clear();
    notifyListeners();
  }

  /// 学习模式取批：从**未学单词**（过滤已学）中按原序截取前 N 个，
  /// 已学单词绝不再被抽中；全部学完后回到空闲并标记整本完成。
  void _beginBatch({required bool advanceOnPass}) {
    final List<Word> unlearned = unlearnedWords;
    if (unlearned.isEmpty) {
      bookCompleted = true;
      _batchWords = const [];
      _questions = const [];
      _questionIndex = 0;
      status = DictationStatus.idle;
      notifyListeners();
      return;
    }
    _batchWords = unlearned.take(targetCount).toList();
    history.clear();
    _advanceOnPass = advanceOnPass;
    _startRound(_buildMixedQuestions(_batchWords), roundNumber: 1);
  }

  void _startRound(List<Question> questions, {required int roundNumber}) {
    _questions = List.of(questions);
    _questionIndex = 0;
    _roundAttempts.clear();
    _wrongWords = [];
    this.roundNumber = roundNumber;
    status = DictationStatus.active;
    notifyListeners();
  }

  void _finishRound() {
    history.add(RoundResult(
      round: roundNumber,
      questions: List.of(_questions),
      attempts: List.of(_roundAttempts),
      wrongWords: List.of(_wrongWords),
    ));
    if (_wrongWords.isEmpty) {
      if (!isReviewMode && _advanceOnPass) {
        _markBatchLearned();
        _advanceLearningIndex();
      }
      _advanceOnPass = false;
      status = DictationStatus.finished;
    } else {
      status = DictationStatus.review;
    }
  }

  /// 本批通关 → 按 **Word** 合并进已学词库（保持学习顺序，去重）
  void _markBatchLearned() {
    for (final Word w in _batchWords) {
      if (!learnedWords
          .any((x) => x.word.toLowerCase() == w.word.toLowerCase())) {
        learnedWords.add(w);
      }
    }
  }

  /// 推进学习指针到本批最后一个词之后；全部学完则重置指针并标记整本完成
  void _advanceLearningIndex() {
    if (_batchWords.isEmpty) return;
    int last = -1;
    for (final Word w in _batchWords) {
      final int i = wordList.lastIndexWhere(
          (x) => x.word.toLowerCase() == w.word.toLowerCase());
      if (i > last) last = i;
    }
    learningIndex = last + 1;
    if (wordList.every((w) => _isLearned(w))) {
      learningIndex = 0;
      bookCompleted = true;
    }
  }

  // ---------- 两阶段混合题目生成 ----------

  /// 生成 2N 道题：前 N 道拼写（第一次独立乱序），后 N 道选义（第二次独立乱序）。
  List<Question> _buildMixedQuestions(List<Word> words) {
    final List<Question> qs = [];
    // 第一阶段：拼写听写
    for (final Word w in _shuffle(words)) {
      qs.add(Question(word: w, type: QuestionType.spelling));
    }
    // 第二阶段：听音选义（第二次独立乱序）
    for (final Word w in _shuffle(words)) {
      final List<String> options = _buildMeaningOptions(w, words);
      qs.add(Question(
        word: w,
        type: QuestionType.multipleChoice,
        options: options,
        correctIndex: options.indexOf(w.meaning),
      ));
    }
    return qs;
  }

  /// 生成选义题的 4 个中文释义选项（含正确项，乱序）：
  /// 优先从本轮单词释义中取 3 个干扰项，不足时从全局词库补齐。
  List<String> _buildMeaningOptions(Word target, List<Word> roundWords) {
    final String correct = target.meaning;
    final Set<String> seen = {correct};
    final List<String> distractors = <String>[];

    // 1) 本轮 N 个单词的中文释义
    for (final Word w in _shuffle(roundWords)) {
      if (w.word.toLowerCase() != target.word.toLowerCase() &&
          seen.add(w.meaning)) {
        distractors.add(w.meaning);
      }
      if (distractors.length >= 3) break;
    }
    // 2) 不足 3 个时从已加载全局词库补齐
    if (distractors.length < 3) {
      for (final Word w in _shuffle(wordList)) {
        if (w.word.toLowerCase() != target.word.toLowerCase() &&
            seen.add(w.meaning)) {
          distractors.add(w.meaning);
        }
        if (distractors.length >= 3) break;
      }
    }
    // 3) 组装 4 个选项并乱序（A/B/C/D 排布）
    final List<String> options = [correct, ...distractors.take(3)];
    options.shuffle(_random);
    return options;
  }

  List<Word> _shuffle(List<Word> source) {
    final List<Word> copy = List.of(source);
    copy.shuffle(_random);
    return copy;
  }

  /// 拼写比对：忽略大小写与首尾标点，压缩内部空白
  bool _isSpellingEqual(String a, String b) {
    String norm(String s) {
      String t = s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      // 去除尾部标点（引号、逗号、句号、分号、冒号、感叹号、问号、括号、破折号）
      const String trailing = "'\"“”’，。.;；:：!?！？()（）—–-";
      while (t.isNotEmpty && trailing.contains(t[t.length - 1])) {
        t = t.substring(0, t.length - 1);
      }
      return t;
    }

    return norm(a) == norm(b);
  }
}
