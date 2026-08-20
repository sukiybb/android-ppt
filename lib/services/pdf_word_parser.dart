import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/word.dart';

/// 从本地 PDF 词表中解析「英文单词 + 中文释义」。
///
/// 流程：
///  1. 使用 syncfusion_flutter_pdf **逐页**抽取 PDF 全部文本（确保不漏页）；
///  2. 按行规范化文本（合并连字符断词、表格 `|`/Tab 分隔符归一化）；
///  3. 用正则逐行匹配多种排版：
///     - 同行式（支持带序号、词性、音标）：
///       `1 excuse n. 借口, 理由, 辩解; v. 原谅, 宽恕`
///     - 两行式 / 表格单元格逐行：`excuse` 换行后跟 `n. 借口...`
///     - 释义换行续接：释义被 PDF 拆成多行时自动拼接
///     - 英文短语拆行：`thank` / `you` → 合并为 `thank you`
///  4. 过滤页眉水印（`List`、`List背单词`、`No.`、`Word`、`Meaning`、`D1…`）
///     与纯词性缩写（`n.`、`v.`、`interj.`…），绝不把它们识别为单词。
class PdfWordParser {
  PdfWordParser._();

  // ---------- 正则与常量 ----------

  /// 第一个中文字符（含 CJK 扩展区）
  static final RegExp _chinese = RegExp(r'[\u4e00-\u9fff]');

  /// 行内是否含英文字母
  static final RegExp _hasLetter = RegExp(r'[A-Za-z]');

  /// 单词形态：1~6 个由字母/撇号/连字符组成的 token（支持 thank you 等短语）
  static final RegExp _wordShape = RegExp(
      r"^[A-Za-z][A-Za-z'’\-]*(?:\s+[A-Za-z][A-Za-z'’\-]*){0,5}$");

  /// 纯数字行（页码/行号）
  static final RegExp _pureNumber = RegExp(r'^\d{1,6}$');

  /// 行首序号：`1 `、`1. `、`12、`、`3)`、`4．` 均支持（序号后可不带分隔符）
  static final RegExp _leadingNumber =
      RegExp(r'^\s*(?:\d{1,4}\s*(?:[.、)．:：]\s*)?)+');

  /// 行首装饰符号
  static final RegExp _leadingBullet = RegExp(r'^\s*[◆●★☆•·▪▫●◦\-–——]+\s*');

  /// 音标，如 `[əˈbændən]` 或 `/əˈbændən/`
  static final RegExp _phonetic = RegExp(r'\s*(?:\[[^\]]*\]|/[^/]*/)\s*');

  /// 行尾词性标注（可多个，字母最多 6 位 + 点，覆盖 interj.）
  static final RegExp _trailingPos = RegExp(r'(?:\s*(?:[a-zA-Z]{1,6}\.))+$');

  /// 行尾分隔符，如 `abandon: 放弃` / `abandon - 放弃`
  static final RegExp _trailingSep = RegExp(r'\s*[:：\-–—]\s*$');

  /// 句末标点（分号是释义内部连接符，不算句末）
  static final RegExp _terminalPunct = RegExp(r'[。！？!?.]$');

  /// 纯词性缩写（黑名单）：n. v. vt. vi. adj. adv. pron. num. art. prep.
  /// conj. interj. int. aux. ad. 及其组合
  static final RegExp _posOnly = RegExp(r'^(?:[a-zA-Z]{1,6}\.)+$');

  /// 词表页眉/水印等噪声词（小写匹配）
  static const Set<String> _noiseWords = {'list', 'word', 'meaning'};

  /// 噪声模式：`list`、`list12`、`d1`、`d12`、`no.`、`page 5` 等
  static final RegExp _noisePattern =
      RegExp(r'^(?:list\d*|d\d+|no\.|page\s*\d*)$');

  // ---------- 对外接口 ----------

  /// 解析 PDF 字节：逐页抽取全部文本后正则提取词条
  static Future<List<Word>> parsePdfBytes(Uint8List bytes) async {
    final PdfDocument document = PdfDocument(inputBytes: bytes);
    try {
      final PdfTextExtractor extractor = PdfTextExtractor(document);
      final StringBuffer buffer = StringBuffer();
      for (int i = 0; i < document.pages.count; i++) {
        buffer.writeln(
            extractor.extractText(startPageIndex: i, endPageIndex: i));
      }
      return extractWords(buffer.toString());
    } finally {
      document.dispose();
    }
  }

  /// 从纯文本中正则提取「英文单词 + 中文释义」。独立为静态方法便于测试。
  static List<Word> extractWords(String rawText) {
    final List<Word> result = [];
    final Set<String> seen = {};

    // ---- 1. 规范化文本 ----
    String text = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    // 表格竖线分隔符 / Tab → 空格
    text = text.replaceAll(RegExp(r'\s*\|\s*'), ' ').replaceAll('\t', ' ');
    final List<String> rawLines = text.split('\n');

    final List<String> lines = <String>[];
    for (int i = 0; i < rawLines.length; i++) {
      String line = rawLines[i].trim();
      if (line.isEmpty) continue;
      // 合并 PDF 连字符断词行：`aban-` + `donment`
      if (line.endsWith('-') &&
          i + 1 < rawLines.length &&
          RegExp(r'^[A-Za-z]').hasMatch(rawLines[i + 1].trim())) {
        line = line.substring(0, line.length - 1) + rawLines[i + 1].trim();
        i++;
      }
      lines.add(line);
    }

    // ---- 2. 逐行解析 ----
    // 待确认词条栈：按出现顺序入栈；中文释义行续接到栈顶词条。
    final List<Word> pending = <Word>[];
    // 上一行是否为带序号的英文行（用于短语拆行合并判断）
    bool prevHadNumber = false;

    void flushAll() {
      for (final Word w in pending) {
        if (w.meaning.isNotEmpty) {
          _add(result, seen, w.word, w.meaning, w.phonetic);
        }
      }
      pending.clear();
    }

    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      if (_pureNumber.hasMatch(line)) {
        prevHadNumber = false;
        continue; // 页码/行号
      }

      final int firstCn = _firstChineseIndex(line);

      if (firstCn < 0) {
        // ---- 无中文行：可能是单词行 ----
        final (String, bool, String)? found = _englishWordLine(line);
        if (found != null) {
          final String wordLine = found.$1;
          final bool hadNumber = found.$2;
          final String phonetic = found.$3;
          if (pending.isNotEmpty &&
              pending.last.meaning.isEmpty &&
              !prevHadNumber &&
              !hadNumber) {
            // 英文短语被拆到相邻两行：thank / you → thank you
            final Word top = pending.last;
            pending[pending.length - 1] = Word(
              word: '${top.word} $wordLine',
              meaning: '',
              phonetic: top.phonetic.isEmpty ? phonetic : top.phonetic,
            );
          } else {
            pending.add(Word(word: wordLine, meaning: '', phonetic: phonetic));
          }
          prevHadNumber = hadNumber;
        } else {
          prevHadNumber = false;
        }
        continue;
      }

      // ---- 有中文行 ----
      final String left = line.substring(0, firstCn).trim();
      final String right = line.substring(firstCn).trim();

      if (_hasLetter.hasMatch(left)) {
        // 同行式：单词 + 释义；也可能是释义行（如 `n. 借口…`）
        final (String, String)? cleaned = _cleanWordPart(left);
        if (cleaned != null) {
          final String word = cleaned.$1;
          final String phonetic = cleaned.$2;
          if (_terminalPunct.hasMatch(right)) {
            _add(result, seen, word, right, phonetic);
          } else {
            pending.add(Word(word: word, meaning: right, phonetic: phonetic));
          }
          prevHadNumber = false;
          continue;
        }
        // 清洗失败（如 left 只是 `n.`、或含水印 `List`）→ 释义续接逻辑
      }

      // ---- 释义行：续接到栈顶词条 ----
      // 含数字或噪声水印（如 `List背单词`）的行不是释义续接，跳过
      if (left.contains(RegExp(r'\d')) || _isNoiseWord(left)) {
        prevHadNumber = false;
        continue;
      }
      if (pending.isNotEmpty) {
        final Word top = pending.last;
        // 音标若在释义行左侧（如 `n. [ɪkˈskjuːz] 借口`），补到栈顶词条
        final String phonetic =
            top.phonetic.isEmpty ? _extractPhoneticFrom(left) : top.phonetic;
        final String extra = line.trim();
        final String joined =
            top.meaning.isEmpty ? extra : '${top.meaning} $extra';
        if (_terminalPunct.hasMatch(joined)) {
          pending.removeLast();
          _add(result, seen, top.word, joined, phonetic);
        } else {
          pending[pending.length - 1] =
              Word(word: top.word, meaning: joined, phonetic: phonetic);
        }
      }
      prevHadNumber = false;
    }

    flushAll();
    return result;
  }

  // ---------- 内部工具 ----------

  /// 第一个中文字符的索引，无中文返回 -1
  static int _firstChineseIndex(String s) {
    final Match? m = _chinese.firstMatch(s);
    return m == null ? -1 : m.start;
  }

  /// 无中文行是否形如「英文单词/短语行」。
  /// 返回 (清洗后的单词行, 是否带序号前缀, 音标)，否则返回 null。
  static (String, bool, String)? _englishWordLine(String line) {
    String s = line.trim();
    if (s.isEmpty || _pureNumber.hasMatch(s)) return null;
    final bool hadNumber = _leadingNumber.hasMatch(s);
    s = s.replaceFirst(_leadingNumber, '').trim();
    if (s.isEmpty || !_hasLetter.hasMatch(s)) return null;
    // 提取并移除音标（如 `excuse [ɪkˈskjuːz]`）
    final String phonetic = _extractPhoneticFrom(s);
    s = s.replaceAll(_phonetic, ' ').trim();
    if (s.isEmpty || !_hasLetter.hasMatch(s)) return null;
    if (s.contains(RegExp(r'\d'))) return null; // 其他数字 → 非词行
    final List<String> tokens =
        s.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty || tokens.length > 6) return null;
    final List<String> cleaned = <String>[];
    for (final String t in tokens) {
      if (_posOnly.hasMatch(t)) return null; // vt. / interj. 不是单词
      if (_isNoiseWord(t)) return null; // No. / List / D1
      final String c = t.replaceAll(RegExp(r'[.,]+$'), '');
      if (c.isEmpty || !_wordShape.hasMatch(c)) return null;
      cleaned.add(c);
    }
    return (cleaned.join(' '), hadNumber, phonetic);
  }

  /// 从文本中提取首个音标（`[...]` 或 `/.../`），去掉括号返回；无则空串
  static String _extractPhoneticFrom(String s) {
    final Match? m = _phonetic.firstMatch(s);
    if (m == null) return '';
    return m.group(0)!.replaceAll(RegExp(r'[\[\]/]'), '').trim();
  }

  /// 清洗「同行式」左边的文本，返回 (纯单词, 音标)；无法构成单词时返回 null。
  /// 依次去除：行首序号 → 装饰符号 → 音标 → 行尾分隔符 → 行尾词性标注。
  static (String, String)? _cleanWordPart(String left) {
    final String phonetic = _extractPhoneticFrom(left);
    String s = left;
    s = s.replaceFirst(_leadingNumber, '');
    s = s.replaceFirst(_leadingBullet, '');
    s = s.replaceAll(_phonetic, ' ').trim();
    s = s.replaceFirst(_trailingSep, ' ').trim();
    s = s.replaceAll(_trailingPos, ' ').trim();
    if (s.isEmpty || !_wordShape.hasMatch(s)) return null;
    if (_posOnly.hasMatch(s)) return null;
    if (_isNoiseWord(s)) return null;
    return (s, phonetic);
  }

  /// 噪声/水印/词性判断（小写）
  static bool _isNoiseWord(String word) {
    final String l = word.toLowerCase().trim();
    if (_noiseWords.contains(l)) return true;
    if (_noisePattern.hasMatch(l)) return true;
    return false;
  }

  /// 加入结果：去重、限长、压缩空白
  static void _add(List<Word> out, Set<String> seen, String word,
      String meaning, [String phonetic = '']) {
    final String w = word.trim();
    final String m = meaning.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (w.isEmpty || m.isEmpty) return;
    if (w.length > 40 || m.length > 200) return;
    if (_posOnly.hasMatch(w)) return;
    if (_isNoiseWord(w)) return;
    final String key = w.toLowerCase();
    if (seen.contains(key)) return;
    seen.add(key);
    out.add(Word(word: w, meaning: m, phonetic: phonetic.trim()));
  }
}
