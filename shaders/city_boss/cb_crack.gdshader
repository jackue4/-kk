// 涩谷 Boss 的地缝（贴地长条，UV.x 沿缝 0 → 1、UV.y 横向）：地面被撕开的一道裂口，和天裂一个画法。
// 先是冷的：里面黑蓝、两沿一片片碎茬、蓝白电丝在茬口上爬；heat 上来 → 缝底冒热光（黄白 / 珊瑚的光道顺着缝往前冲）、电丝变金，这时晶刺顶出来。
// len / wid = 这条的长宽（米）。reach 0 → 1 裂到哪；heat 0 冷 → 1 热；fade 0 → 1 合上。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float reach = 1.0;
uniform float heat = 0.0;
uniform float fade = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float len = 60.0;
uniform float wid = 6.0;

float edge(float m, float side, float lay) {
	float sk = m * 0.34 + lay * 13.0 + side * 37.0 + seed * 7.0;
	return cb_saw(sk) + cb_saw(sk * 2.7 + 5.0) * 0.5 + cb_saw(sk * 7.1) * 0.2;
}

void fragment() {
	float m = UV.x * len;
	float y = UV.y * 2.0 - 1.0;
	float cy = (texture(nz_a, vec2(m * 0.016 + seed, 0.3)).r - 0.5) * 0.55 + cb_saw(m * 0.22 + seed) * 0.10;
	float side = step(cy, y);
	float d = abs(y - cy);
	float tipd = (reach * len - m);
	float op = smoothstep(0.0, 9.0, tipd) * smoothstep(0.0, 4.0, m) * (1.0 - fade);
	float hair = smoothstep(-0.2, 0.4, tipd) * smoothstep(0.0, 1.0, m) * (1.0 - fade);
	float base = (0.34 + 0.12 * heat) * op + 0.018 * hair;
	float w0 = base * max(1.0 + 0.85 * edge(m + y * 1.6, side, 0.0), 0.1);
	float w1 = (base + 0.13 * op) * max(1.0 + 0.85 * edge(m + y * 1.6, side, 1.0), 0.1);
	float d0 = d - w0;
	float d1 = d - w1;
	vec3 col = vec3(0.0);
	float a = 0.0;
	// 外面一层光
	float gl = exp(-max(d0, 0.0) * 4.5) * hair;
	a = gl * 0.35;
	col = p_ind * 0.2 * a + mix(mix(p_blu, p_vio, 0.5), mix(p_mag, p_cor, 0.6), heat) * gl * (0.28 + 0.35 * heat);
	// 碎茬
	float g = texture(nz_b, vec2(y * 0.4, m * 0.11 + seed)).r;
	float l1 = cb_st(0.0, -d1) * hair;
	vec3 fc = mix(p_ind * 0.45, mix(p_vio, p_crm, heat) * 0.8, cb_st(0.48, g));
	col = mix(col, fc, l1);
	a = max(a, l1);
	// 里面：冷 = 黑蓝星云，热 = 往前冲的光道
	float l0 = cb_st(0.0, -d0) * hair;
	float v = clamp((y - cy) / max(w0, 0.02), -1.0, 1.0);
	float nb = texture(nz_a, vec2(m * 0.05 + seed, y * 0.35 + t * 0.05)).r;
	vec3 ic = p_ind * mix(0.08, 0.6, smoothstep(0.35, 0.8, nb)) + p_mag * smoothstep(0.62, 0.85, nb) * 0.5;
	vec3 hc = cb_lanes(m / max(wid * 0.22, 0.5), v, t * 26.0, seed, 0.25 + 0.3 * heat).rgb;
	ic = mix(ic, hc * 1.1, smoothstep(0.35, 0.8, heat + (nb - 0.5) * 0.5));
	// 快炸了：缝底先亮起一条硬边的热线，越来越宽
	float pre = smoothstep(0.05, 0.45, heat) * (1.0 - step(0.46, heat));
	float ln = pre * 0.55 - abs(v + (g - 0.45) * 0.8);
	ic = mix(ic, mix(p_crm, p_cor, cb_st(0.10, ln)), cb_st(0.0, ln));
	ic = mix(ic, p_yel * 1.1, cb_st(0.28, ln));
	col = mix(col, ic, l0);
	a = max(a, l0);
	// 电丝
	float tk = floor(t * 15.0);
	float e1 = texture(nz_a, vec2(m * 0.06, y * 0.4) + vec2(cb_h1(tk), cb_h1(tk + 5.0))).b;
	float seg = smoothstep(0.3, 0.65, texture(nz_a, vec2(m * 0.03 - t * 0.3, 0.7 + side * 0.2)).r);
	float el = exp(-abs(d0 + (e1 - 0.35) * 0.05) * 26.0) * (0.45 + 0.85 * seg);
	vec3 ec = mix(mix(p_blu, p_ice, 0.5), p_yel, smoothstep(0.3, 0.8, heat));
	col += mix(ec, vec3(1.0), clamp(el * 1.2 - 0.2, 0.0, 1.0)) * el * hair * 1.25;
	a = max(a, clamp(el, 0.0, 1.0) * hair * 0.8);
	// 缝尖：一团往前窜的白光
	float tip = exp(-tipd * tipd * 0.10) * exp(-d * d * 14.0) * step(reach, 0.995) * step(0.005, reach);
	col += mix(p_ice, vec3(1.0), 0.5) * tip * 1.4;
	float e = (1.0 - smoothstep(0.86, 1.0, abs(y))) * (1.0 - smoothstep(0.985, 1.0, UV.x));
	ALBEDO = cb_tone(col) * e;
	ALPHA = clamp(a, 0.0, 1.0) * e;
}
