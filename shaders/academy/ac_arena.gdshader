shader_type spatial;
// 学院大厅两侧擂台的台面（2026-12-11）：花纹全按世界坐标算，网格只是一格一格的方块（arena_floor.gd 要一格一格地碎）。
// 西（-150）青蓝「白虎」，东（+150）粉紫「青龙」。
render_mode cull_back, specular_disabled;
#include "res://shaders/academy/ac_light.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;

vec3 C(vec3 s) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return s;
#else
	return pow(max(s, vec3(0.0)), vec3(2.2));
#endif
}

float band(float x, float a, float b) {
	float fw = max(fwidth(x), 1e-5);
	return smoothstep(a - fw, a + fw, x) * (1.0 - smoothstep(b - fw, b + fw, x));
}

float ln(float x, float w) {
	float fw = max(fwidth(x), 1e-5);
	float d = abs(fract(x - 0.5) - 0.5);
	return (1.0 - smoothstep(w, w + fw * 1.3, d)) * (1.0 - smoothstep(0.18, 0.5, fw));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float s = wpos.x < 0.0 ? -1.0 : 1.0;
	vec2 p = vec2(wpos.x - s * 150.0, wpos.z + 28.0);
	float r = length(p);
	float a = atan(p.x, -p.y) / 6.2831853;
	float oc = max(max(abs(p.x), abs(p.y)), (abs(p.x) + abs(p.y)) * 0.70710678);
	vec3 k1 = s < 0.0 ? vec3(0.14, 0.82, 1.0) : vec3(1.0, 0.31, 0.64);
	vec3 k2 = s < 0.0 ? vec3(0.18, 0.40, 1.0) : vec3(0.58, 0.36, 1.0);
	// 底：浅灰蓝的大方砖
	vec2 q = wpos.xz / 4.0;
	vec3 c = vec3(0.855, 0.890, 0.955) * (1.0 - 0.030 * mod(floor(q.x) + floor(q.y), 2.0));
	c = mix(c, c * vec3(0.80, 0.85, 0.94), max(ln(q.x, 0.012), ln(q.y, 0.012)) * 0.7);
	// 外圈：深蓝带 + 斜纹
	float rim = band(oc, 28.5, 40.0);
	c = mix(c, vec3(0.70, 0.78, 0.95), rim);
	float stripe = step(0.5, fract((p.x + p.y) * 0.16)) ;
	c = mix(c, mix(vec3(0.17, 0.25, 0.60), k2 * 0.75, 0.25), band(oc, 31.6, 33.2) * stripe);
	// 中圈：一块一块的扇形
	float ring = band(r, 13.0, 19.0);
	float seg = step(0.5, fract(a * 16.0));
	c = mix(c, mix(vec3(0.77, 0.84, 0.97), vec3(0.67, 0.76, 0.96), seg), ring);
	// 正中的徽：深蓝圆 + 白六边形
	float navy = 1.0 - smoothstep(6.4 - fwidth(r), 6.4 + fwidth(r), r);
	c = mix(c, vec3(0.16, 0.24, 0.60), navy);
	float hx = max(abs(p.x) * 0.8660254 + abs(p.y) * 0.5, abs(p.y));
	c = mix(c, vec3(0.96, 0.98, 1.0), band(hx, 4.2, 4.8));
	float sp = min(abs(p.x), abs(p.y));
	float star = 1.0 - smoothstep(0.0, 0.35, abs(p.x) * abs(p.y) - 0.35 * (1.0 - clamp(r / 3.6, 0.0, 1.0)));
	c = mix(c, k1, star * step(r, 3.6));
	// 发光线：两道环、八道辐条、八角框
	float g = band(r, 20.4, 20.9) + band(r, 11.6, 11.9) + band(oc, 28.0, 28.5);
	float sk = abs(fract(a * 8.0 - 0.5 + 0.5 * 0.0) - 0.5) * 6.2831853 * r / 8.0;
	g += (1.0 - smoothstep(0.16, 0.16 + fwidth(sk), sk)) * step(20.9, r) * step(oc, 28.0);
	g += ln(a * 48.0, 0.10) * band(r, 19.4, 20.0);
	g = clamp(g, 0.0, 1.0);
	// 往里收的箭头（八个方向）
	float dv = abs(fract(a * 8.0) - 0.5) * 2.0;
	float ar = fract((r + dv * 4.0) * 0.28 + TIME * 0.25);
	float arrow = band(ar, 0.1, 0.42) * step(r, 27.0) * step(22.4, r) * step(dv, 0.16 + 0.0 * sp);
	c = mix(c, k1, arrow * 0.85);
	vec3 gc = mix(k1, k2, 0.5 + 0.5 * sin(a * 12.566 + TIME * 0.5));
	c = mix(c, gc, g);
	ALBEDO = C(c);
	EMISSION = C(gc * g * (0.30 + 0.62 * night) + k1 * arrow * (0.25 + 0.4 * night));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
