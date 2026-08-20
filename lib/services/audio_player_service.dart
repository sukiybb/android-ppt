import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../models/pronunciation_settings.dart';

/// 统一音频播放管理器：
/// - 发音源为「真人网络发音」时，优先播放有道在线音频（美音 type=0 / 英音 type=1），
///   网络超时或失败时**自动回退**到系统离线 TTS；
/// - 发音源为「系统离线 TTS」时直接使用 flutter_tts；
/// - 口音与语速统一取自 [settings]（美音 en-US / 英音 en-GB，语速 0.5x~1.2x）。
///
/// 播放器按需懒加载，避免在未使用时占用资源/触发平台通道。
class AudioPlayerService {
  FlutterTts? _tts;
  AudioPlayer? _player;

  /// 当前发音偏好（由设置页修改并持久化）
  PronunciationSettings settings = const PronunciationSettings();

  FlutterTts get _ttsInstance => _tts ??= FlutterTts();
  AudioPlayer get _playerInstance => _player ??= AudioPlayer();

  /// 播放一个单词的发音：网络真人发音优先，失败自动回退 TTS
  Future<void> speak(String word) async {
    if (word.trim().isEmpty) return;
    if (settings.source == PronunciationSource.online) {
      final bool ok = await _playOnline(word);
      if (ok) return;
    }
    await _playTts(word);
  }

  /// 有道在线发音：按语速播放，6 秒内未开始播放视为失败
  Future<bool> _playOnline(String word) async {
    try {
      final AudioPlayer p = _playerInstance;
      await p.stop();
      // 播放速率：1.0 = 正常，UI 滑块 0.5x~1.2x 直接映射
      await p.setPlaybackRate(settings.rate.clamp(0.5, 1.2));
      await p
          .play(UrlSource(settings.youdaoUrl(word)))
          .timeout(const Duration(seconds: 6));
      return true;
    } catch (_) {
      // 无网 / 超时 / 解码失败 → 交给 TTS 回退
      await _playerInstance.stop();
      return false;
    }
  }

  /// 系统离线 TTS：按设置应用口音与语速
  Future<void> _playTts(String word) async {
    final FlutterTts t = _ttsInstance;
    try {
      await t.setLanguage(settings.languageCode);
      // flutter_tts API 约定：0.5 = 正常语速（Android 插件内部 ×2 映射到原生 1.0）。
      // UI 滑块是「正常速率的倍数」（1.0 = 正常，范围 0.5x~1.2x），
      // 因此换算为 flutter_tts 值 = rate × 0.5（0.25~0.6，落在 0.0~1.0 区间）。
      await t.setSpeechRate(settings.rate.clamp(0.5, 1.2) * 0.5);
      await t.setPitch(1.0);
      await t.setVolume(1.0);
      await t.stop();
      await t.speak(word);
    } catch (_) {
      // TTS 引擎不可用（如未安装）时静默失败
    }
  }

  /// 停止当前播放
  Future<void> stop() async {
    await _player?.stop();
    await _tts?.stop();
  }

  Future<void> dispose() async {
    await _player?.dispose();
    await _tts?.stop();
  }
}
