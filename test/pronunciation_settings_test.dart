import 'package:flutter_test/flutter_test.dart';
import 'package:word_dictation/models/pronunciation_settings.dart';

void main() {
  group('PronunciationSettings', () {
    test('默认值：美音 / 真人网络发音 / 0.9x', () {
      const s = PronunciationSettings();
      expect(s.accent, Accent.us);
      expect(s.source, PronunciationSource.online);
      expect(s.rate, 0.9);
    });

    test('口音映射：美音 en-US/type=0，英音 en-GB/type=1', () {
      const us = PronunciationSettings(accent: Accent.us);
      const uk = PronunciationSettings(accent: Accent.uk);
      expect(us.languageCode, 'en-US');
      expect(us.youdaoType, 0);
      expect(uk.languageCode, 'en-GB');
      expect(uk.youdaoType, 1);
    });

    test('有道发音 URL 生成', () {
      const us = PronunciationSettings(accent: Accent.us);
      expect(us.youdaoUrl('hello'),
          'https://dict.youdao.com/dictvoice?type=0&audio=hello');
      const uk = PronunciationSettings(accent: Accent.uk);
      expect(uk.youdaoUrl('thank you'),
          'https://dict.youdao.com/dictvoice?type=1&audio=thank%20you');
    });

    test('JSON 序列化往返', () {
      const s = PronunciationSettings(
          accent: Accent.uk, source: PronunciationSource.offline, rate: 0.7);
      final restored = PronunciationSettings.fromJson(s.toJson());
      expect(restored, s);
    });

    test('JSON 缺失字段回退默认值', () {
      final restored = PronunciationSettings.fromJson(const {});
      expect(restored, const PronunciationSettings());
    });

    test('copyWith 只修改指定字段', () {
      const s = PronunciationSettings();
      final changed = s.copyWith(accent: Accent.uk);
      expect(changed.accent, Accent.uk);
      expect(changed.source, PronunciationSource.online);
      expect(changed.rate, 0.9);
    });
  });
}
