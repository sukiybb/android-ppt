import 'word.dart';

/// 题目类型：拼写听写 / 听音选义（四选一）
enum QuestionType { spelling, multipleChoice }

/// 一道题：始终对应**一个 Word 实体**。
/// - 拼写题：用户输入英文拼写；
/// - 选义题：朗读单词，从 4 个中文释义中四选一。
///
/// 约束：2N 道题只对应 N 个 Word；结算与复习库按 Word 存取，禁止按题入库。
class Question {
  final Word word;
  final QuestionType type;

  /// 4 个中文释义选项（仅 [QuestionType.multipleChoice] 使用，已乱序）
  final List<String> options;

  /// 正确选项索引（仅选义题使用）
  final int correctIndex;

  const Question({
    required this.word,
    required this.type,
    this.options = const [],
    this.correctIndex = -1,
  });
}

/// 单题作答记录
class QuestionAttempt {
  final Question question;
  final bool correct;
  final int round;

  /// 拼写题：用户输入的拼写
  final String? input;

  /// 选义题：用户点击的选项索引（-1 表示未作答/跳过）
  final int? choiceIndex;

  const QuestionAttempt({
    required this.question,
    required this.correct,
    required this.round,
    this.input,
    this.choiceIndex,
  });

  /// 用户答案的展示文本
  String get userAnswerDisplay {
    if (input != null) return input!;
    final int? idx = choiceIndex;
    if (idx != null && idx >= 0 && idx < question.options.length) {
      return question.options[idx];
    }
    return '（未作答）';
  }
}
