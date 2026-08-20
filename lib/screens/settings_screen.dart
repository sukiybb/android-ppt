import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../app_settings.dart';
import '../managers/dictation_manager.dart';
import '../models/pronunciation_settings.dart';
import '../models/visual_settings.dart';
import '../models/word.dart';
import '../services/audio_player_service.dart';
import '../services/pdf_word_parser.dart';
import '../services/word_store.dart';
import '../widgets/app_background.dart';
import '../widgets/glass.dart';

/// 全功能毛玻璃设置页：词表管理 / 画面与视觉 / 语音与发音。
/// 所有修改即时生效并持久化到 shared_preferences。
class SettingsScreen extends StatefulWidget {
  final DictationManager manager;
  final AudioPlayerService audio;
  final WordStore store;

  const SettingsScreen({
    super.key,
    required this.manager,
    required this.audio,
    required this.store,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  String? _error;

  AppSettings get _settings => SettingsScope.of(context);

  // ---------- 词表管理 ----------

  Future<void> _pickPdf() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (file == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        _fail('读取 PDF 失败');
        return;
      }
      final List<Word> words = await PdfWordParser.parsePdfBytes(bytes);
      if (words.isEmpty) {
        _fail('未从该 PDF 解析出「英文单词+中文释义」');
        return;
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = null;
      });
      widget.manager.restoreProgress(
        words: words,
        index: 0,
        learned: widget.manager.learnedWords,
        mistakes: widget.manager.mistakes,
      );
      await widget.store.saveWords(words);
      await widget.store.saveLearningIndex(0);
      _settings.setSourceName(file.name);
      _toast('已导入 ${words.length} 词');
    } catch (e) {
      _fail('解析失败：$e');
    }
  }

  Future<void> _resetProgress() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重置学习进度？'),
        content: const Text('将清空学习进度与已学词库，从第 1 词重新开始（错题本保留）。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('重置'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // 同步清空内存数据与 SharedPreferences（learning_index / learned_words）
    widget.manager.resetProgress();
    await widget.store.saveLearningIndex(0);
    await widget.store.saveLearnedWords(const []);
    _toast('学习进度已重置');
  }

  // ---------- 画面与视觉 ----------

  Future<void> _pickWallpaper() async {
    try {
      final List<PlatformFile> files =
          await FilePicker.pickFiles(type: FileType.image);
      final PlatformFile? file = files.isEmpty ? null : files.first;
      if (file == null) return;
      final Directory dir = await getApplicationDocumentsDirectory();
      await dir.create(recursive: true);
      final String name = file.name;
      final int dot = name.lastIndexOf('.');
      final String ext = dot >= 0 ? name.substring(dot + 1) : 'jpg';
      // 唯一文件名：避免同名路径导致图片缓存不刷新，且每次更换都生成新文件
      final String target = '${dir.path}${Platform.pathSeparator}'
          'app_bg_${DateTime.now().millisecondsSinceEpoch}.$ext';
      if (file.path != null && file.path!.isNotEmpty) {
        await File(file.path!).copy(target);
      } else {
        final Uint8List bytes = await file.readAsBytes();
        await File(target).writeAsBytes(bytes);
      }
      // 清理旧壁纸文件，避免沙箱目录堆积
      final String? old = _settings.visual.wallpaperPath;
      if (old != null && old != target) {
        try {
          final File oldFile = File(old);
          if (oldFile.existsSync()) await oldFile.delete();
        } catch (_) {
          // 旧文件删除失败不阻塞切换
        }
      }
      // 清除 Flutter 内存图片缓存，确保新壁纸立即刷新生效
      PaintingBinding.instance.imageCache.clear();
      _settings.setVisual(_settings.visual.copyWith(wallpaperPath: target));
    } catch (e) {
      _toast('壁纸设置失败：$e');
    }
  }

  // ---------- 工具 ----------

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(title,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700)),
    );
  }

  Widget _glassCard(List<Widget> children) {
    return GlassSurface(
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _divider() => const Divider(height: 20);

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = _settings;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('设置'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: AppBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: settings,
            builder: (context, _) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _section('词表管理'),
                  _buildWordListSection(settings),
                  const SizedBox(height: 20),
                  _section('画面与视觉'),
                  _buildVisualSection(settings),
                  const SizedBox(height: 20),
                  _section('语音与发音'),
                  _buildVoiceSection(settings),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ---------- 词表管理 ----------

  Widget _buildWordListSection(AppSettings settings) {
    final DictationManager m = widget.manager;
    final String name = settings.sourceName;
    return _glassCard([
      Row(
        children: [
          const Icon(Icons.description_outlined, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? '未导入词表' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (m.wordList.isNotEmpty)
                  Text('共 ${m.wordList.length} 词',
                      style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: _busy ? null : _pickPdf,
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.folder_open, size: 18),
            label: Text(_busy ? '解析中' : '导入 PDF'),
          ),
        ],
      ),
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!,
            style: TextStyle(
                color: Theme.of(context).colorScheme.error, fontSize: 13)),
      ],
      _divider(),
      Row(
        children: [
          const Icon(Icons.restart_alt, size: 20),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('重置学习进度',
                style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: _resetProgress,
            child: const Text('重置'),
          ),
        ],
      ),
    ]);
  }

  // ---------- 画面与视觉 ----------

  Widget _buildVisualSection(AppSettings settings) {
    final VisualSettings v = settings.visual;
    final String? wallpaper = v.wallpaperPath;
    final bool hasWallpaper =
        wallpaper != null && File(wallpaper).existsSync();
    return _glassCard([
      Row(
        children: [
          if (hasWallpaper)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.file(
                File(wallpaper),
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.image_outlined, size: 48),
              ),
            )
          else
            const Icon(Icons.wallpaper, size: 44),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('自定义壁纸',
                style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: _pickWallpaper,
            child: Text(hasWallpaper ? '更换壁纸' : '选择壁纸'),
          ),
        ],
      ),
      _divider(),
      const Text('视觉风格', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<GlassStyle>(
          segments: const [
            ButtonSegment(
                value: GlassStyle.gaussian, label: Text('普通高斯模糊')),
            ButtonSegment(value: GlassStyle.liquid, label: Text('液态玻璃')),
          ],
          selected: {v.style},
          showSelectedIcon: false,
          onSelectionChanged: (s) =>
              settings.setVisual(v.copyWith(style: s.first)),
        ),
      ),
      _divider(),
      Row(
        children: [
          const Expanded(child: Text('模糊度')),
          Text('${v.blurRadius.round()}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
      Slider(
        value: v.blurRadius.clamp(0, 30).toDouble(),
        min: 0,
        max: 30,
        divisions: 30,
        label: '${v.blurRadius.round()}',
        onChanged: (x) => settings.setVisual(v.copyWith(blurRadius: x)),
      ),
      Row(
        children: [
          const Expanded(child: Text('遮罩透明度')),
          Text('${(v.opacity * 100).round()}%',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
      Slider(
        value: v.opacity.clamp(0.05, 0.60).toDouble(),
        min: 0.05,
        max: 0.60,
        label: '${(v.opacity * 100).round()}%',
        onChanged: (x) => settings.setVisual(v.copyWith(opacity: x)),
      ),
      _divider(),
      const Text('遮罩色调', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<GlassTintTone>(
          segments: const [
            ButtonSegment(value: GlassTintTone.light, label: Text('浅色')),
            ButtonSegment(value: GlassTintTone.dark, label: Text('深色')),
          ],
          selected: {v.tintTone},
          showSelectedIcon: false,
          onSelectionChanged: (s) =>
              settings.setVisual(v.copyWith(tintTone: s.first)),
        ),
      ),
    ]);
  }

  // ---------- 语音与发音 ----------

  Widget _buildVoiceSection(AppSettings settings) {
    final PronunciationSettings p = settings.pronunciation;
    return _glassCard([
      const Text('发音口音', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      _radioTile(
        title: '美音 (en-US)',
        selected: p.accent == Accent.us,
        onTap: () =>
            settings.setPronunciation(p.copyWith(accent: Accent.us)),
      ),
      _radioTile(
        title: '英音 (en-GB)',
        selected: p.accent == Accent.uk,
        onTap: () =>
            settings.setPronunciation(p.copyWith(accent: Accent.uk)),
      ),
      _divider(),
      const Text('发音引擎', style: TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      _radioTile(
        title: '真人网络发音',
        selected: p.source == PronunciationSource.online,
        onTap: () => settings
            .setPronunciation(p.copyWith(source: PronunciationSource.online)),
      ),
      _radioTile(
        title: '系统 TTS',
        selected: p.source == PronunciationSource.offline,
        onTap: () => settings
            .setPronunciation(p.copyWith(source: PronunciationSource.offline)),
      ),
      _divider(),
      Row(
        children: [
          const Expanded(child: Text('语速')),
          Text('${p.rate.toStringAsFixed(1)}x',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
      Slider(
        value: p.rate.clamp(0.5, 1.2).toDouble(),
        min: 0.5,
        max: 1.2,
        divisions: 14,
        label: '${p.rate.toStringAsFixed(1)}x',
        onChanged: (x) => settings
            .setPronunciation(p.copyWith(rate: double.parse(x.toStringAsFixed(1)))),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => widget.audio.speak('hello world'),
          icon: const Icon(Icons.volume_up),
          label: const Text('试听发音'),
        ),
      ),
    ]);
  }

  Widget _radioTile({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 0,
      dense: true,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_off,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(title),
      onTap: onTap,
    );
  }
}
