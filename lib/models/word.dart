/// 一个词条：英文单词 + 中文释义 +（可选）音标
class Word {
  final String word;
  final String meaning;

  /// 音标（如 `ɪkˈskjuːz`；解析不到时为空字符串）
  final String phonetic;

  const Word({
    required this.word,
    required this.meaning,
    this.phonetic = '',
  });

  String get display => '$word  $meaning';

  factory Word.fromJson(Map<String, dynamic> json) => Word(
        word: json['w'] as String? ?? '',
        meaning: json['m'] as String? ?? '',
        phonetic: json['p'] as String? ?? '',
      );

  Map<String, dynamic> toJson() =>
      {'w': word, 'm': meaning, if (phonetic.isNotEmpty) 'p': phonetic};

  /// 按单词（忽略大小写）判等，用于去重
  @override
  bool operator ==(Object other) =>
      other is Word && other.word.toLowerCase() == word.toLowerCase();

  @override
  int get hashCode => word.toLowerCase().hashCode;

  @override
  String toString() => display;
}
