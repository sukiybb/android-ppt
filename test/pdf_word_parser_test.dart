import 'package:flutter_test/flutter_test.dart';
import 'package:word_dictation/services/pdf_word_parser.dart';

void main() {
  group('PdfWordParser.extractWords', () {
    // ---------- 基础排版 ----------

    test('同行式：单词 + 词性 + 中文释义', () {
      final words = PdfWordParser.extractWords('abandon v. 放弃；抛弃');
      expect(words, hasLength(1));
      expect(words.first.word, 'abandon');
      expect(words.first.meaning, '放弃；抛弃');
    });

    test('同行式：带编号与音标', () {
      final words =
          PdfWordParser.extractWords('1. abandon [əˈbændən] 放弃；抛弃');
      expect(words, hasLength(1));
      expect(words.first.word, 'abandon');
      expect(words.first.meaning, '放弃；抛弃');
    });

    test('同行式：带冒号/连字符分隔', () {
      final words =
          PdfWordParser.extractWords('abandon: 放弃；抛弃\nability - 能力');
      expect(words, hasLength(2));
      expect(words[0].word, 'abandon');
      expect(words[1].word, 'ability');
      expect(words[1].meaning, '能力');
    });

    test('两行式：单词行 + 释义行', () {
      final words = PdfWordParser.extractWords('abandon\n放弃；抛弃');
      expect(words, hasLength(1));
      expect(words.first.word, 'abandon');
      expect(words.first.meaning, '放弃；抛弃');
    });

    test('释义被拆多行时自动续接', () {
      final words = PdfWordParser.extractWords('abandon v. 放弃；\n抛弃');
      expect(words, hasLength(1));
      expect(words.first.meaning, '放弃； 抛弃');
    });

    test('连字符断词行合并', () {
      final words = PdfWordParser.extractWords('aban-\ndonment 放弃');
      expect(words, hasLength(1));
      expect(words.first.word, 'abandonment');
    });

    test('去重（忽略大小写）', () {
      final words = PdfWordParser.extractWords('Abandon 放弃\nabandon 抛弃');
      expect(words, hasLength(1));
      expect(words.first.word, 'Abandon');
    });

    test('空输入返回空列表', () {
      expect(PdfWordParser.extractWords(''), isEmpty);
      expect(PdfWordParser.extractWords('   \n\n 123 \n'), isEmpty);
    });

    // ---------- List背单词 表格 PDF 关键场景 ----------

    test('同行式：带空格序号（List背单词 表格行）', () {
      final words = PdfWordParser.extractWords('1 excuse n. 借口, 理由, 辩解; v. 原谅, 宽恕');
      expect(words, hasLength(1));
      expect(words.first.word, 'excuse');
      expect(words.first.meaning, '借口, 理由, 辩解; v. 原谅, 宽恕');
    });

    test('同行式：带空格序号 + 多词性释义', () {
      final words = PdfWordParser.extractWords('3 yes ad. 是; n. 是, 同意; int. 是');
      expect(words, hasLength(1));
      expect(words.first.word, 'yes');
      expect(words.first.meaning, '是; n. 是, 同意; int. 是');
    });

    test('同行式：带序号 + 英文短语（thank you）', () {
      final words = PdfWordParser.extractWords('10 thank you 感谢你(们)');
      expect(words, hasLength(1));
      expect(words.first.word, 'thank you');
      expect(words.first.meaning, '感谢你(们)');
    });

    test('表格竖线分隔符归一化', () {
      final words = PdfWordParser.extractWords(
          '1 | excuse | n. 借口, 理由, 辩解; v. 原谅, 宽恕\n'
          '10 | thank you | 感谢你(们)');
      expect(words, hasLength(2));
      expect(words.map((w) => w.word), containsAll(['excuse', 'thank you']));
    });

    test('单元格逐行：单词行 + 释义行交替', () {
      final words = PdfWordParser.extractWords(
          'excuse\nn. 借口, 理由, 辩解; v. 原谅, 宽恕\n'
          'me\npron. 我\n'
          'thank you\n感谢你(们)');
      expect(words, hasLength(3));
      expect(words.map((w) => w.word), containsAll(['excuse', 'me', 'thank you']));
      expect(words.firstWhere((w) => w.word == 'me').meaning, 'pron. 我');
    });

    test('单元格逐行：带序号的单词行 + 释义行交替', () {
      final words = PdfWordParser.extractWords(
          '1 excuse\nn. 借口, 理由, 辩解; v. 原谅, 宽恕\n'
          '2 me\npron. 我\n'
          '10 thank you\n感谢你(们)');
      expect(words, hasLength(3));
      expect(words.map((w) => w.word),
          containsAll(['excuse', 'me', 'thank you']));
    });

    test('英文短语被拆到相邻两行时合并（thank / you）', () {
      final words = PdfWordParser.extractWords('thank\nyou\n感谢你(们)');
      expect(words, hasLength(1));
      expect(words.first.word, 'thank you');
      expect(words.first.meaning, '感谢你(们)');
    });

    test('页眉水印与表头不识别为单词', () {
      final words = PdfWordParser.extractWords(
          'List\nList背单词\nNo. Word Meaning D1 D2\n'
          '1 excuse n. 借口\n2 me pron. 我');
      expect(words, hasLength(2));
      expect(words.map((w) => w.word), containsAll(['excuse', 'me']));
      expect(words.map((w) => w.word.toLowerCase()),
          isNot(contains('list')));
      expect(words.map((w) => w.word.toLowerCase()),
          isNot(contains('no.')));
      expect(words.map((w) => w.word.toLowerCase()),
          isNot(contains('meaning')));
    });

    test('List背单词 水印不污染释义', () {
      final words = PdfWordParser.extractWords('1 excuse n. 借口\nList背单词\n2 me pron. 我');
      expect(words, hasLength(2));
      expect(words.first.word, 'excuse');
      expect(words.first.meaning, '借口');
      expect(words[1].word, 'me');
    });

    test('纯词性缩写不识别为单词', () {
      final words = PdfWordParser.extractWords(
          'n. 借口\nv. 原谅\nvt. 宽恕\n'
          '1 hello int. 你好\n2 me pron. 我');
      expect(words, hasLength(2));
      expect(words.map((w) => w.word), containsAll(['hello', 'me']));
    });

    test('词性黑名单全量覆盖', () {
      final words = PdfWordParser.extractWords(
          'n. 名词\nv. 动词\nadj. 形容词\nadv. 副词\npron. 代词\n'
          'num. 数词\nart. 冠词\nprep. 介词\nconj. 连词\n'
          'interj. 感叹词\nint. 感叹\naux. 助词\nvt. 及物\nvi. 不及物\n'
          'ad. 副词\n1 apple n. 苹果');
      expect(words, hasLength(1));
      expect(words.first.word, 'apple');
    });

    test('跳过页码与干扰行', () {
      final words = PdfWordParser.extractWords(
          '12\n第 1 页\nabandon v. 放弃\nUnit 1\nability n. 能力');
      expect(words, hasLength(2));
      expect(words.map((w) => w.word), containsAll(['abandon', 'ability']));
    });

    test('多词条混合排版', () {
      final words = PdfWordParser.extractWords(
          'abandon v. 放弃；抛弃\n1. ability n. 能力\n'
          'abnormal\nadj. 反常的\nabsolute [ˈæbsəluːt] 绝对的');
      expect(words, hasLength(4));
      expect(words.map((w) => w.word),
          containsAll(['abandon', 'ability', 'abnormal', 'absolute']));
    });

    test('无释义的英文行不构成词条', () {
      final words = PdfWordParser.extractWords('Introduction\n\nabandon 放弃');
      expect(words, hasLength(1));
      expect(words.first.word, 'abandon');
    });

    test('捕获音标：同行式带编号与音标', () {
      final words =
          PdfWordParser.extractWords('1. abandon [əˈbændən] 放弃；抛弃');
      expect(words, hasLength(1));
      expect(words.first.word, 'abandon');
      expect(words.first.meaning, '放弃；抛弃');
      expect(words.first.phonetic, 'əˈbændən');
    });

    test('捕获音标：两行式音标在释义行左侧', () {
      final words = PdfWordParser.extractWords(
          'excuse\nn. [ɪkˈskjuːz] 借口；理由');
      expect(words, hasLength(1));
      expect(words.first.word, 'excuse');
      expect(words.first.phonetic, 'ɪkˈskjuːz');
    });

    test('捕获音标：单词行自带音标（无中文行）', () {
      final words =
          PdfWordParser.extractWords('absolute [ˈæbsəluːt]\n绝对的');
      expect(words, hasLength(1));
      expect(words.first.word, 'absolute');
      expect(words.first.meaning, '绝对的');
      expect(words.first.phonetic, 'ˈæbsəluːt');
    });

    test('无音标时 phonetic 为空字符串', () {
      final words = PdfWordParser.extractWords('abandon v. 放弃');
      expect(words, hasLength(1));
      expect(words.first.phonetic, '');
    });
  });
}
