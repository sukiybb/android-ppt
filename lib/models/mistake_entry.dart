import 'word.dart';

/// 错题本条目：按单词（忽略大小写）去重，累计答错次数与最近答错时间。
/// 与「已学词库」一样按 Word 实体存取，绝不按题入库。
class MistakeEntry {
  final Word word;
  final int count;
  final DateTime lastWrongAt;

  const MistakeEntry({
    required this.word,
    required this.count,
    required this.lastWrongAt,
  });

  factory MistakeEntry.fromJson(Map<String, dynamic> json) => MistakeEntry(
        word: Word.fromJson(json['w'] as Map<String, dynamic>),
        count: (json['c'] as num?)?.toInt() ?? 1,
        lastWrongAt:
            DateTime.tryParse(json['t'] as String? ?? '') ?? DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'w': word.toJson(),
        'c': count,
        't': lastWrongAt.toIso8601String(),
      };
}
