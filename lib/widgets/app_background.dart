import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../models/visual_settings.dart';

/// 全 App 统一的背景层：自定义壁纸（存在且可读时）或默认靛蓝渐变，
/// 再按遮罩色调叠一层可读性遮罩；子内容绘制在背景之上。
class AppBackground extends StatelessWidget {
  final Widget child;

  const AppBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final VisualSettings v = SettingsScope.of(context).visual;
    final String? path = v.wallpaperPath;
    final bool validWallpaper =
        path != null && path.isNotEmpty && File(path).existsSync();

    final Color overlay = v.tintTone == GlassTintTone.dark
        ? Colors.black.withValues(alpha: 0.30)
        : Colors.white.withValues(alpha: 0.05);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (validWallpaper)
          Image.file(
            File(path),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const _DefaultBackground(),
          )
        else
          const _DefaultBackground(),
        ColoredBox(color: overlay),
        child,
      ],
    );
  }
}

/// 默认渐变背景（设计系统靛蓝主色）
class _DefaultBackground extends StatelessWidget {
  const _DefaultBackground();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4F46E5), Color(0xFF6366F1), Color(0xFF312E81)],
        ),
      ),
    );
  }
}

/// 液态玻璃折射着色器管理器：懒加载 lens.frag，失败时静默降级。
class LensShaderManager {
  LensShaderManager._();

  static final LensShaderManager instance = LensShaderManager._();

  ui.FragmentProgram? _program;
  bool _loading = false;

  bool get isReady => _program != null;

  /// 启动时调用（fire-and-forget）。测试/不支持环境加载失败不影响运行。
  Future<void> ensureLoaded() async {
    if (_program != null || _loading) return;
    _loading = true;
    try {
      _program = await ui.FragmentProgram.fromAsset('shaders/lens.frag');
    } catch (_) {
      // 着色器不可用 → 液态玻璃自动降级为「模糊 + 高光」
    } finally {
      _loading = false;
    }
  }

  /// 生成折射滤镜；不可用时返回 null（调用方跳过该层）。
  ui.ImageFilter? lensFilter() {
    final ui.FragmentProgram? p = _program;
    if (p == null || !ui.ImageFilter.isShaderFilterSupported) return null;
    try {
      final ui.FragmentShader shader = p.fragmentShader();
      // 引擎自动绑定 u_size（前 2 个 float）与 u_texture；
      // 自定义 uniform 从 float 索引 2 起：u_refraction / u_aberration。
      // 强度刻意压低：高折射会把背景白字拖进玻璃面形成“文字反射”，
      // 保持轻微弯曲感即可，避免文字拖影。
      shader.setFloat(2, 0.18);
      shader.setFloat(3, 0.0008);
      return ui.ImageFilter.shader(shader);
    } catch (_) {
      return null;
    }
  }
}
