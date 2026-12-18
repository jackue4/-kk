// 涩谷 Boss 的立体预警筒（开口圆筒，半径 1、高 0~1）：「这一圈、这么高，别待」。
// 上下两沿是爬着蓝白电丝的撕边，筒身上一根根细电弧连着上下；危险色（绛红 → 珊瑚的光道）从底往上涨，涨满 = 打下来。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float fill = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float hgt = 60.0;       // 高（米）
uniform float circ = 600.0;     // 周长（米）
uniform float fade = 0.0;

void fragment() {
	float y = UV.y * hgt;
	float x = UV.x * circ;
	float face = FRONT_FACING ? 1.0 : 0.55;
	float rep = max(floor(circ / 90.0 + 0.5), 1.0);
	float tk = floor(t * 15.0);
	vec3 col = vec3(0.0);
	float a = 0.0;
	// 危险色：涨到 fill 的高度，越靠前沿越实；身上是往上流的长条纹，镂空
	float n1 = texture(nz_b, vec2(y * 0.014 - t * 0.55 + seed, UV.x * rep * 1.0)).r;
	float n2 = texture(nz_b, vec2(y * 0.026 - t * 0.9, UV.x * rep * 2.0 + 0.3)).r;
	float n = n1 * 0.65 + n2 * 0.42;
	float fr = fill + (n1 - 0.42) * 0.10;
	float below = cb_st(0.0, fr - UV.y);
	float near = 1.0 - clamp((fill - UV.y) / 0.45, 0.0, 1.0);
	float lane = cb_st(mix(0.64, 0.40, near), n) * below;
	float hi = cb_st(mix(0.78, 0.60, near), n) * below;
	vec3 lc = mix(mix(p_crm, p_vio, 0.35), p_cor, hi);
	a = below * 0.10 + lane * 0.42;
	col = mix(p_crm * 0.5, lc, step(0.01, lane)) * a;
	// 前沿：一道硬边的黄线，下面垂着珊瑚色的短须
	float df = (fr - UV.y) * hgt;
	float fe = cb_st(0.0, df) * (1.0 - cb_st(0.0, df - 0.75)) * step(0.001, fill);
	float fb = cb_st(0.0, df) * cb_st(0.0, n2 * 5.5 - 0.9 - df) * step(0.001, fill);
	col = mix(col, p_cor, fb * 0.85);
	a = max(a, fb * 0.85);
	col = mix(col, mix(p_org, p_yel, 0.4 + 0.6 * fill) * 1.1, fe);
	a = max(a, fe);
	col += p_mag * exp(-abs(df) * 0.6) * 0.25 * step(0.001, fill);
	// 细电弧：从底爬到顶，一拍一换
	float arc = texture(nz_a, vec2(UV.x * rep * 2.0 + cb_h1(tk * 0.5 + seed), y * 0.022 + cb_h1(tk * 0.5))).b;
	float el = smoothstep(0.70, 0.98, arc) * 0.8;
	// 两沿：撕边 + 电丝
	float j = cb_saw(x * 0.42 + seed) * 1.2 + cb_saw(x * 1.3) * 0.5;
	float e1 = (texture(nz_a, vec2(UV.x * rep * 3.0 + tk * 0.37, y * 0.1)).b - 0.4) * 1.2;
	float d0 = abs(y - 0.5 + j * 0.5 + e1);
	float d1 = abs(hgt - 0.9 - y + j * 0.5 + e1);
	float rim = exp(-min(d0, d1) * 3.4) + exp(-min(d0, d1) * 0.55) * 0.22;
	float seg = smoothstep(0.25, 0.6, texture(nz_a, vec2(UV.x * rep * 1.0 - t * 0.25, 0.4)).r);
	el += rim * (0.55 + 0.75 * seg);
	vec3 ec = mix(mix(p_blu, p_ice, 0.45), p_yel, smoothstep(0.75, 1.0, fill));
	col += mix(ec, vec3(1.0), clamp(el - 0.55, 0.0, 1.0)) * el * 1.1;
	a = max(a, clamp(el * 0.6, 0.0, 0.9));
	// 沿底下压一条墨蓝，白地上也读得出
	float dk = exp(-min(d0, d1) * 0.5) * 0.35;
	a = max(a, dk);
	float nf = smoothstep(2.0, 12.0, length(VERTEX)) * (1.0 - fade) * face;
	ALBEDO = cb_tone(col) * nf;
	ALPHA = clamp(a, 0.0, 1.0) * nf;
}
