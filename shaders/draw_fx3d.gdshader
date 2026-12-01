shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// 启灵 · 星界里的光（2026-11-30，scripts/inherit/draw_stage.gd）：一张加色面片，mode 选画什么——
//   0 一团柔光（卡背后的晕、流星头）   1 一道竖着的光柱（UV.y 0 = 顶，1 = 贴水面；p0 = 顶上淡出多长，p1 = 竖纹的密度）
//   2 流星尾（UV.y 0 = 尾梢，1 = 头）   3 水面上一圈推开的光环（p0 = 半径 0..1，p1 = 环宽）
//   4 从天门垂下来的一扇天光（UV.y 0 = 天门，1 = 落到水面）   5 一道雷（带子，UV.x 横过带宽）   6 卡背后的一圈放射光
// 颜色按屏幕色写，出口处桌面渲染器再转线性（见 draw_sky.gdshader）。

uniform int mode = 0;
uniform vec3 col = vec3(1.0);
uniform float k = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float p0 = 0.2;
uniform float p1 = 1.0;
uniform float soft = 0.0;          // 光柱：1 = 芯粗一点、柔一点（远处那根通天的）
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

vec3 to_out(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

void fragment() {
	vec2 u = UV - 0.5;
	float a = 0.0;
	vec3 c = col;
	if (mode == 0) {
		float d = clamp(length(u) * 2.0, 0.0, 1.0);
		a = pow(1.0 - d, 2.4) + pow(1.0 - d, 9.0) * 0.8;
	} else if (mode == 1) {
		float x = u.x * 2.0;
		float streak = texture(noise_tex, vec2(UV.x * 1.3 + seed, UV.y * p1 - t * 0.55)).r;
		float fine = texture(noise_tex, vec2(UV.x * 4.0 + seed * 3.0, UV.y * p1 * 2.0 - t * 1.1)).b;
		float core = exp(-x * x * mix(90.0, 16.0, soft));
		float wide = exp(-x * x * 7.5) * (0.35 + 0.9 * streak) * (0.6 + 0.6 * fine);
		float fade = smoothstep(0.0, max(p0, 0.001), UV.y) * (1.0 - smoothstep(0.985, 1.0, UV.y));
		a = (core * mix(1.25, 0.8, soft) + wide * mix(0.42, 0.7, soft)) * fade * (1.0 - x * x);
		c = mix(col, vec3(1.0), core * 0.6);
	} else if (mode == 2) {
		float w = mix(0.12, 1.0, UV.y * UV.y);
		float x = u.x * 2.0 / w;
		a = exp(-x * x * 5.0) * pow(UV.y, 1.7);
		a += exp(-x * x * 22.0) * pow(UV.y, 5.0) * 1.5;
		c = mix(col, vec3(1.0), pow(UV.y, 4.0) * 0.7);
	} else if (mode == 3) {
		float d = length(u) * 2.0;
		float x = (d - p0) / max(p1, 0.001);
		a = exp(-x * x) * (1.0 - p0) * step(d, 1.0);
		a += exp(-x * x * 9.0) * (1.0 - p0) * 0.8 * step(d, 1.0);
	} else if (mode == 4) {
		float n = texture(noise_tex, vec2(UV.x * 1.6 + seed, t * 0.03)).r;
		float n2 = texture(noise_tex, vec2(UV.x * 5.0 + seed * 2.0, UV.y * 0.3 - t * 0.05)).b;
		a = pow(smoothstep(0.3, 0.85, n), 2.0) * (0.5 + 0.8 * n2) * sin(UV.x * PI) * (1.0 - UV.y * 0.75) * smoothstep(0.0, 0.06, UV.y);
	} else if (mode == 6) {
		// 6：卡背后的一圈放射光（揭晓那一下；p0 = 正中留多大的空）
		float d = length(u) * 2.0;
		float ang = atan(u.y, u.x) / TAU;
		float n = texture(noise_tex, vec2(ang * 2.0 + seed, t * 0.05 + seed)).r;
		float n2 = texture(noise_tex, vec2(ang * 5.0 - t * 0.03, 0.4 + seed)).b;
		float rays = pow(smoothstep(0.32, 0.8, n * 0.7 + n2 * 0.45), 1.5);
		float fall = pow(max(1.0 - d, 0.0), 1.3);
		a = rays * fall * smoothstep(0.0, max(p0, 0.001), d) * 1.3 + pow(max(1.0 - d, 0.0), 5.0) * 0.5;
	} else {
		// 5：一道雷（一条带子，UV.x 横过带宽）
		float x = u.x * 2.0;
		float core = exp(-x * x * 34.0);
		a = core * 1.7 + exp(-x * x * 3.4) * 0.42;
		c = mix(col, vec3(1.0), core * 0.85);
	}
	ALBEDO = to_out(c * a * k);
}
