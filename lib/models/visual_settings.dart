/// 玻璃视觉风格：普通高斯模糊 / 液态玻璃
enum GlassStyle { gaussian, liquid }

/// 玻璃遮罩色调：浅色 / 深色（同时驱动 App 明暗主题）
enum GlassTintTone { light, dark }

/// 画面与视觉设置：自定义壁纸、玻璃风格、模糊度、透明度与遮罩色调。
/// 通过 [toJson]/[fromJson] 持久化到 shared_preferences，修改即时全局生效。
class VisualSettings {
  /// 壁纸图片本地路径（null = 使用默认渐变背景）
  final String? wallpaperPath;

  /// 玻璃风格：普通高斯模糊 or 液态玻璃
  final GlassStyle style;

  /// 模糊半径（0 ~ 30）
  final double blurRadius;

  /// 玻璃遮罩透明度（0.0 ~ 1.0）
  final double opacity;

  /// 遮罩色调：浅色（白色遮罩）/ 深色（黑色遮罩）
  final GlassTintTone tintTone;

  const VisualSettings({
    this.wallpaperPath,
    this.style = GlassStyle.liquid,
    this.blurRadius = 18,
    this.opacity = 0.18,
    this.tintTone = GlassTintTone.light,
  });

  VisualSettings copyWith({
    String? wallpaperPath,
    bool clearWallpaper = false,
    GlassStyle? style,
    double? blurRadius,
    double? opacity,
    GlassTintTone? tintTone,
  }) {
    return VisualSettings(
      wallpaperPath:
          clearWallpaper ? null : (wallpaperPath ?? this.wallpaperPath),
      style: style ?? this.style,
      blurRadius: blurRadius ?? this.blurRadius,
      opacity: opacity ?? this.opacity,
      tintTone: tintTone ?? this.tintTone,
    );
  }

  factory VisualSettings.fromJson(Map<String, dynamic> json) {
    return VisualSettings(
      wallpaperPath: json['wallpaper'] as String?,
      style: json['style'] == 'gaussian' ? GlassStyle.gaussian : GlassStyle.liquid,
      blurRadius: (json['blur'] as num?)?.toDouble() ?? 18,
      opacity: (json['opacity'] as num?)?.toDouble() ?? 0.18,
      tintTone: json['tint'] == 'dark' ? GlassTintTone.dark : GlassTintTone.light,
    );
  }

  Map<String, dynamic> toJson() => {
        'wallpaper': wallpaperPath,
        'style': style == GlassStyle.gaussian ? 'gaussian' : 'liquid',
        'blur': blurRadius,
        'opacity': opacity,
        'tint': tintTone == GlassTintTone.dark ? 'dark' : 'light',
      };

  @override
  bool operator ==(Object other) =>
      other is VisualSettings &&
      other.wallpaperPath == wallpaperPath &&
      other.style == style &&
      other.blurRadius == blurRadius &&
      other.opacity == opacity &&
      other.tintTone == tintTone;

  @override
  int get hashCode => Object.hash(wallpaperPath, style, blurRadius, opacity, tintTone);
}
