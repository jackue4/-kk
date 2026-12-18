// 涩谷 Boss 的贴地冲击环（方片，半宽 1）：圆柱波脚下那一圈 —— 最外沿一道黄白的硬边，后面拖着往回抽的珊瑚 / 绛红 / 靛紫长丝。
// r = 现在推到哪（0~1）、w = 拖尾宽、k = 0 → 1 收掉、turns = 绕一圈重复几次（整数）
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float r = 0.5;
uniform float w = 0.2;
uniform float k = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float turns = 6.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float rr = length(p);
	float d = (r - rr) / max(w, 0.001);          // 0 前沿 → 1 尾巴梢
	if (d < -0.15 || d > 1.0) {
		discard;
	}
	float an = atan(p.y, p.x) / 6.2831853 + 0.5;
	float sw = an * turns + d * 0.10;
	float n1 = textureLod(nz_b, vec2(d * 0.30 + t * 0.35 + seed, sw), 0.5).r;
	float n2 = textureLod(nz_b, vec2(d * 0.5 + t * 0.5 + seed, sw * 2.0 + 0.3), 0.5).r;
	float n = n1 * 0.65 + n2 * 0.42;
	float e = d + (n1 - 0.42) * 0.14;
	float q = n - mix(0.22, 0.86, pow(clamp(d, 0.0, 1.0), 0.6)) - k * 0.6;
	float body = smoothstep(-0.02, 0.02, e) * smoothstep(-0.03, 0.03, q);
	float h = 0.86 - d * 1.5 + (n - 0.45) * 1.5 - k * 0.5;
	vec3 c = cb_hot(clamp(h, 0.0, 1.0));
	c = mix(c, p_vio, cb_st(0.45, d + (n2 - 0.5) * 0.8));
	c = mix(c, p_ind, cb_st(0.72, d + (n2 - 0.5) * 0.8));
	float g = exp(-abs(d) * 7.0) * 0.22 * (1.0 - k);
	vec3 col = c * body + mix(p_mag, p_cor, 0.5) * g;
	ALBEDO = cb_tone(col) * (1.0 - smoothstep(0.7, 1.0, k));
	ALPHA = clamp(body + g * 0.25, 0.0, 1.0) * (1.0 - smoothstep(0.7, 1.0, k));
}
