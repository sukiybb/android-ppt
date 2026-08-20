/// 发音口音：美音 / 英音
enum Accent { us, uk }

/// 发音源：真人网络发音（有道在线音频）/ 系统离线 TTS
enum PronunciationSource { online, offline }

/// 发音偏好配置：口音、发音源、语速（0.5x ~ 1.2x，默认 0.9x）。
/// 通过 [toJson]/[fromJson] 持久化到 shared_preferences。
class PronunciationSettings {
  final Accent accent;
  final PronunciationSource source;
  final double rate;

  const PronunciationSettings({
    this.accent = Accent.us,
    this.source = PronunciationSource.online,
    this.rate = 0.9,
  });

  /// TTS 语言代码
  String get languageCode => accent == Accent.us ? 'en-US' : 'en-GB';

  /// 有道发音 type 参数：美音 0 / 英音 1
  int get youdaoType => accent == Accent.us ? 0 : 1;

  /// 真人网络发音 URL（https 规避 Android 明文流量限制）
  String youdaoUrl(String word) =>
      'https://dict.youdao.com/dictvoice?type=$youdaoType'
      '&audio=${Uri.encodeComponent(word)}';

  PronunciationSettings copyWith({
    Accent? accent,
    PronunciationSource? source,
    double? rate,
  }) {
    return PronunciationSettings(
      accent: accent ?? this.accent,
      source: source ?? this.source,
      rate: rate ?? this.rate,
    );
  }

  factory PronunciationSettings.fromJson(Map<String, dynamic> json) {
    return PronunciationSettings(
      accent: json['accent'] == 'uk' ? Accent.uk : Accent.us,
      source: json['source'] == 'offline'
          ? PronunciationSource.offline
          : PronunciationSource.online,
      rate: (json['rate'] as num?)?.toDouble() ?? 0.9,
    );
  }

  Map<String, dynamic> toJson() => {
        'accent': accent == Accent.uk ? 'uk' : 'us',
        'source':
            source == PronunciationSource.offline ? 'offline' : 'online',
        'rate': rate,
      };

  @override
  bool operator ==(Object other) =>
      other is PronunciationSettings &&
      other.accent == accent &&
      other.source == source &&
      other.rate == rate;

  @override
  int get hashCode => Object.hash(accent, source, rate);
}
