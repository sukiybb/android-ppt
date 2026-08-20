import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../models/visual_settings.dart';
import 'app_background.dart' show LensShaderManager;

/// 玻璃表面：把背景拷贝按当前视觉设置处理后，再叠内容与高光。
///
/// 处理管线（与 Backdrop 库一致的顺序）：
///  引擎模糊 ⇒（液态玻璃模式）折射/色差着色器 ⇒ 遮罩色调 ⇒ 内容 ⇒ 镜面高光。
/// 高斯模糊模式仅做「引擎模糊 + 遮罩色调 + 描边」。
class GlassSurface extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;

  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
  });

  @override
  Widget build(BuildContext context) {
    final VisualSettings v = SettingsScope.of(context).visual;
    final bool liquid = v.style == GlassStyle.liquid;

    // 零值保护：模糊度 ≤ 0 时跳过 BackdropFilter，避免 Impeller 下 sigma=0 黑屏
    final double blur = v.blurRadius.clamp(0, 30).toDouble();
    final bool useBlur = blur > 0.01;

    final bool dark = v.tintTone == GlassTintTone.dark;
    final Color tint = dark
        ? Colors.black.withValues(alpha: v.opacity.clamp(0.10, 0.60))
        : Colors.white.withValues(alpha: v.opacity.clamp(0.05, 0.50));
    final Color rim = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.30);

    // 内容 + 遮罩底色 + 高光层（液态玻璃才有镜面高光）
    Widget surface = Container(
      decoration: BoxDecoration(
        color: tint,
        borderRadius: borderRadius,
        border: Border.all(color: rim, width: 1),
      ),
      child: Stack(
        children: [
          child,
          if (liquid)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _LiquidGlassPainter(
                    radius: borderRadius.topLeft.x,
                    dark: dark,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    // 液态玻璃：模糊之上再叠折射/色差层
    if (liquid) {
      final ui.ImageFilter? lens = LensShaderManager.instance.lensFilter();
      if (lens != null) {
        surface = BackdropFilter(filter: lens, child: surface);
      }
    }
    // 最外层：引擎模糊（模糊度为 0 时跳过，呈现清透效果）
    if (useBlur) {
      surface = BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: ui.TileMode.clamp,
        ),
        child: surface,
      );
    }

    return ClipRRect(borderRadius: borderRadius, child: surface);
  }
}

/// 液态玻璃镜面高光：顶部柔和亮带 + 内缘光（刻意压低强度，
/// 避免在玻璃上形成类似“反射白字”的高反差拖影）。
class _LiquidGlassPainter extends CustomPainter {
  final double radius;
  final bool dark;

  _LiquidGlassPainter({required this.radius, required this.dark});

  @override
  void paint(Canvas canvas, Size size) {
    final RRect rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.save();
    canvas.clipRRect(rrect);

    // ① 顶部斜向柔和亮带：白 0.14 → 透明（原 0.30，调低避免文字泛白/反光感）
    final Paint sheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: dark ? 0.07 : 0.14),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.6],
      ).createShader(rrect.outerRect);
    canvas.drawRect(rrect.outerRect, sheen);

    // ② 内缘细光（上/左边缘更亮）
    final Paint edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: dark ? 0.14 : 0.30),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(rrect.outerRect);
    canvas.drawRRect(
      rrect.deflate(1.2),
      edge,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.dark != dark;
}
