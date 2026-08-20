import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/mistake_entry.dart';
import '../models/pronunciation_settings.dart';
import '../models/visual_settings.dart';
import '../models/word.dart';

/// 持久化词表、听写设置、学习进度、已学词库、错题本、视觉设置与发音偏好
/// （SharedPreferences 存 JSON），避免退出 App 后进度丢失。
class WordStore {
  static const String _wordsKey = 'dict_words_v1';
  static const String _countKey = 'dict_count_v1';
  static const String _indexKey = 'dict_learning_index_v1';
  static const String _learnedKey = 'dict_learned_v1';
  static const String _pronKey = 'dict_pronunciation_v1';
  static const String _visualKey = 'dict_visual_v1';
  static const String _mistakesKey = 'dict_mistakes_v1';
  static const String _sourceNameKey = 'dict_source_name_v1';

  // ---------- 词表 ----------

  Future<void> saveWords(List<Word> words) async {
    final prefs = await SharedPreferences.getInstance();
    final String json = jsonEncode(words.map((w) => w.toJson()).toList());
    await prefs.setString(_wordsKey, json);
  }

  Future<List<Word>?> loadWords() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_wordsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => Word.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  // ---------- 单次听写词数 ----------

  Future<void> saveCount(int count) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_countKey, count);
  }

  Future<int> loadCount([int fallback = 10]) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_countKey) ?? fallback;
  }

  // ---------- 学习进度指针（顺序分批位置） ----------

  Future<void> saveLearningIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_indexKey, index);
  }

  Future<int> loadLearningIndex([int fallback = 0]) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_indexKey) ?? fallback;
  }

  // ---------- 已学词库（复习库） ----------

  Future<void> saveLearnedWords(List<Word> words) async {
    final prefs = await SharedPreferences.getInstance();
    final String json = jsonEncode(words.map((w) => w.toJson()).toList());
    await prefs.setString(_learnedKey, json);
  }

  Future<List<Word>> loadLearnedWords() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_learnedKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => Word.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ---------- 词表来源名 ----------

  Future<void> saveSourceName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sourceNameKey, name);
  }

  Future<String> loadSourceName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_sourceNameKey) ?? '';
  }

  // ---------- 错题本 ----------

  Future<void> saveMistakes(List<MistakeEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    final String json = jsonEncode(entries.map((e) => e.toJson()).toList());
    await prefs.setString(_mistakesKey, json);
  }

  Future<List<MistakeEntry>> loadMistakes() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_mistakesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => MistakeEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ---------- 视觉设置 ----------

  Future<void> saveVisualSettings(VisualSettings s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_visualKey, jsonEncode(s.toJson()));
  }

  Future<VisualSettings> loadVisualSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_visualKey);
    if (raw == null || raw.isEmpty) return const VisualSettings();
    try {
      return VisualSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const VisualSettings();
    }
  }

  // ---------- 发音偏好 ----------

  Future<void> savePronunciationSettings(PronunciationSettings s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pronKey, jsonEncode(s.toJson()));
  }

  Future<PronunciationSettings> loadPronunciationSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(_pronKey);
    if (raw == null || raw.isEmpty) return const PronunciationSettings();
    try {
      return PronunciationSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const PronunciationSettings();
    }
  }
}
