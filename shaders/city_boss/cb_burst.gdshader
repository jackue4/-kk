// 涩谷 Boss 的光团（正对镜头的面片，半宽 1）：炮口 / 落点 / 爆开都用它（照参考图一左下那颗）。
// 一团不规则的黄白热球，硬边：黄白 → 黄 → 橙 → 珊瑚；外面粉红的软光、往四周卷的紫烟，贴着球绕两三道细弧。
// k：0 → 1 = 生 → 灭（hold = 1 时不管 k，一直亮着跳）。size 由脚本缩放。ground = 1：下半边压扁（落在地上）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float k = 0.0;
uniform float hold = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float power = 1.0;
uniform float smoke = 1.0;
uniform float pull = 0.6;       // 往镜头方向挪多少（× 半宽）：压在光身前面
uniform float cold = 0.0;       // 1 = 天裂那一套冷色（蓝白芯、靛蓝烟）

void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz);
	vec4 c = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	// 顺着视线往镜头挪（画面上的位置和大小都不变，只是压到前面）
	float f = 1.0 - min(sc * pull / max(length(c.xyz), 0.1), 0.6);
	c.xyz *= f;
	c.xy += VERTEX.xy * sc * f;
	POSITION = PROJECTION_MATRIX * c;
	VERTEX = c.xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float an = atan(p.y, p.x) / 6.2831853;
	float u = k * (1.0 - hold);
	float fade = smoothstep(1.0, 0.72, r);
	// 球：大块的起伏 + 细碎的毛边，一拍二地跳
	float tk = floor(t * 24.0) / 24.0;
	float n1 = texture(nz_a, p * 0.42 + vec2(seed, tk * 0.55)).r;
	float n2 = texture(nz_a, vec2(an * 2.0 + seed, r * 0.55 - tk * 1.2)).g;
	float n3 = texture(nz_b, vec2(r * 0.45 - t * 0.8 + seed, an * 2.0 + seed)).r;
	float R = mix(0.40, 0.56, 1.0 - (1.0 - u) * (1.0 - u));
	float m = R - r + (n1 - 0.5) * 0.22 + (n2 - 0.5) * 0.13 + (n3 - 0.42) * 0.09;
	m -= u * u * 0.62;                                  // 老了从外往里、从噪声暗处蚀掉
	float h = m / 0.34 + (1.0 - u) * 0.18;
	float body = cb_st(0.0, m);
	vec3 hotc = cb_hot(clamp(h * 0.95 + 0.10, 0.0, 1.0));
	vec3 coldc = mix(p_vio, p_blu, cb_st(0.25, h));
	coldc = mix(coldc, p_ice, cb_st(0.45, h));
	coldc = mix(coldc, vec3(1.0), cb_st(0.68, h));
	vec3 bc = mix(hotc, coldc, cold);
	float life = 1.0 - smoothstep(0.55, 1.0, u);
	// 紫烟：球后面往外卷，边是画出来的
	float s1 = texture(nz_a, p * 0.36 + vec2(seed * 2.0, -t * 0.12) - p * u * 0.12).r;
	float s2 = texture(nz_a, p * 0.9 + vec2(-seed, t * 0.1)).a;
	float sm = 0.92 - r * 1.05 + (s1 - 0.5) * 1.15 + (s2 - 0.5) * 0.16 - u * 0.5;
	float sa = smoothstep(0.30, 0.40, sm) * 0.50 + smoothstep(0.52, 0.58, sm) * 0.30;
	sa *= smoke * fade * life;
	vec3 sc = mix(mix(p_vio, p_mag, 0.35) * 0.75, mix(p_ind, p_vio, 0.3), cb_st(0.55, s1));
	sc = mix(sc, mix(p_ind, p_blu, 0.3), cold * 0.8);
	vec3 col = sc * sa;
	float a = sa;
	// 粉红软光
	float g = max(exp(-r * r * 4.2) - 0.03, 0.0) * fade * life * power;
	col += mix(mix(p_mag, p_cor, 0.45), mix(p_blu, p_vio, 0.3), cold) * g * 0.75;
	// 细弧：绕着球的两三道
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float ar = R * (1.12 + 0.20 * fi) * (1.0 + u * 0.5) + (n1 - 0.5) * 0.05;
		float w = 0.010 + 0.006 * cb_h1(fi + seed);
		float seg = fract(an + cb_h1(fi * 3.0 + seed) + t * (0.5 - 0.35 * fi));
		float ln = smoothstep(w, w * 0.35, abs(r - ar)) * smoothstep(0.0, 0.08, seg) * smoothstep(0.34, 0.18, seg);
		vec3 lc = mix(i == 1 ? p_ind : p_yel, i == 1 ? p_ind : p_ice, cold);
		col = mix(col, lc * 1.1, ln * life);
		a = max(a, ln * life);
	}
	col = mix(col, bc * mix(1.0, 1.35, smoothstep(0.7, 1.0, h)), body * life);
	a = mix(a, 1.0, body * life);
	ALBEDO = cb_tone(col);
	ALPHA = clamp(a, 0.0, 1.0);
}
