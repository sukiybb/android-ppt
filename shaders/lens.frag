// 液态玻璃折射着色器：作为 BackdropFilter 的 ImageFilter 使用。
// 引擎约定：第一个 uniform 必须是 vec2（u_size，自动绑定纹理尺寸），
// 第一个 sampler2D（u_texture）自动绑定滤镜输入（背景拷贝）。
// 效果：边缘折射弯曲 + 色差（chromatic aberration）+ 轻微饱和度提升。
#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;
uniform float u_refraction;
uniform float u_aberration;
uniform sampler2D u_texture;

out vec4 frag_color;

void main() {
  // 除零保护：u_size 由引擎自动绑定，极小尺寸时防止除零
  vec2 size = max(u_size, vec2(0.0001));
  vec2 uv = FlutterFragCoord().xy / size;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  // 以画面中心为透镜中心，越靠边缘折射越强
  vec2 delta = uv - vec2(0.5);
  float dist = length(delta);
  vec2 dir = dist < 0.0001 ? vec2(0.0) : delta / dist;
  float bend = 1.0 + u_refraction * dist * dist;
  vec2 refr = vec2(0.5) + dir * (dist * bend);
  // 分通道采样产生色差
  vec2 r0 = clamp(refr + vec2(u_aberration, 0.0), 0.0, 1.0);
  vec2 g0 = clamp(refr, 0.0, 1.0);
  vec2 b0 = clamp(refr - vec2(u_aberration, 0.0), 0.0, 1.0);
  vec3 col = vec3(
      texture(u_texture, r0).r, texture(u_texture, g0).g, texture(u_texture, b0).b);
  // 轻微饱和度提升（液态玻璃的 vibrancy）
  float luma = dot(col, vec3(0.299, 0.587, 0.114));
  col = mix(vec3(luma), col, 1.22);
  frag_color = vec4(col, 1.0);
}
