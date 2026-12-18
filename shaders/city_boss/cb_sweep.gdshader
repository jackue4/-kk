// 涩谷 Boss 回旋横扫的刀幕（开口圆筒，半径 1、高 0~1）：刀头是一道弓形的黄白热刃，后面拖着和激光一样的硬边光道，
// 越往尾巴越散 —— 先烧成一条条分开的珊瑚 / 绛红长丝，梢上是靛紫的尖。head = 刀头在圈上的位置（0~1，可超）、trail = 拖多长（圈）、dirn = 转向。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float head = 0.0;
uniform float trail = 0.3;
uniform float dirn = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float aspect = 9.0;     // 周长 ÷ 高

void fragment() {
	float v = UV.y * 2.0 - 1.0;
	// 刀头是弓形：中间往前、两头往后
	float bow = v * v * 0.055;
	float d = fract((head - UV.x) * dirn) ;         // 在刀头后面多远（圈）
	d = d - bow;
	if (d < 0.0 || d > trail || trail < 0.002) {
		discard;
	}
	float u = d / trail;                            // 0 刀头 → 1 尾巴梢
	float z = d * aspect * 2.0;
	float s1 = texture(nz_b, vec2(z * 0.030 - t * 0.5 + seed, v * 0.10 + seed)).r;
	float s2 = texture(nz_b, vec2(z * 0.030 + seed * 2.0, v * 0.085 + 0.4)).r;
	float s3 = texture(nz_b, vec2(z * 0.070 + seed, v * 0.30 + 0.17)).r;
	float tip = 1.0 - abs(v);
	float hh = 0.92 - pow(u, 0.6) * 0.72 + (s1 - 0.42) * 1.45 + (s3 - 0.45) * 0.4 - v * v * 0.32 + smoothstep(0.05, 0.0, u) * 0.5;
	vec3 c = cb_hot(clamp(hh, 0.0, 1.0));
	float dk = 0.43 + u * 0.50 + (s2 - 0.46) * 1.8 - smoothstep(0.10, 0.0, u);
	c = mix(c, p_vio, cb_st(0.56, dk));
	c = mix(c, p_ind, cb_st(0.68, dk));
	float lg = (s3 - 0.35) * 1.6 + u * 0.15 + (v - 0.4) * 0.35;
	c = mix(c, p_lav, cb_st(0.62, lg) * smoothstep(0.05, 0.2, u));
	// 刀头的白热刃 + 前沿一线淡紫
	float ed = smoothstep(0.020, 0.012, d) ;
	c = mix(c, p_core * 1.3, ed);
	c = mix(c, p_lav, smoothstep(0.0035, 0.002, d));
	// 尾巴：从条纹暗处断开，越往后断得越多；上下沿收尖
	float n = s1 * 0.55 + s3 * 0.55;
	float a = cb_st(0.0, n - mix(-0.4, 0.86, pow(u, 0.8)) + 0.04);
	a *= cb_st(0.0, tip - 0.04 - u * 0.30 + (s3 - 0.5) * 0.35);
	float face = FRONT_FACING ? 1.0 : 0.0;
	c = mix(mix(c, mix(p_crm, p_ind, 0.4), 0.5) * 0.85, c, face);
	float nf = smoothstep(2.0, 10.0, length(VERTEX));
	ALBEDO = cb_tone(c * a) * nf;
	ALPHA = a * mix(0.96, 0.80, u) * nf;
}
