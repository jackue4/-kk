// 涩谷 Boss 的圆柱波（cb_fx.gd 的 wave()；开口圆筒 半径 1、高 0~1）：把那道激光弯成一圈往外推。
// 判定带（solid 以下）= 顺着圈飞转的硬边光道：上沿一道淡紫高光，黄白 / 橙 / 珊瑚，底下咬进靛蓝的尖舌；
// 再往上 = 紫 / 品红的长刃，顺着转的方向往后掠着甩上去，越高越碎（不判定，撑体积用）。
// 朝外的一面亮，内壁压成绛紫 —— 看得出是一圈立着的墙。mirror = 1：空中的环，中线是光道，刃往上下两边甩。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float t = 0.0;
uniform float seed = 0.0;
uniform float life = 1.0;       // 1 → 0 收掉：光道烧穿、刃先没
uniform float grow = 1.0;       // 0 → 1 蹿起来
uniform float solid = 0.4;
uniform float mirror = 0.0;
uniform float circ = 60.0;      // 周长 ÷ 判定带半高（光道的长宽比）
uniform float flare = 0.1;
uniform float blades = 1.0;
uniform float spin = 1.0;

void vertex() {
	float v = mirror > 0.5 ? abs(UV.y * 2.0 - 1.0) : UV.y;
	VERTEX.xz *= 1.0 + flare * v * v;
}

void fragment() {
	float v = mirror > 0.5 ? abs(UV.y * 2.0 - 1.0) : UV.y;
	float sgn = mirror > 0.5 ? sign(UV.y - 0.5) : 1.0;
	float h = v / max(grow, 0.02);
	// 绕一圈要接得上：整圈重复整数次
	float rep = max(floor(circ / 42.0 + 0.5), 1.0);
	float z = UV.x * rep * 41.667;                  // 42 个半高 = 噪声横着一整张（0.024 × 41.667 = 1）
	float face = FRONT_FACING ? 1.0 : 0.0;
	// ---- 判定带 ----
	float b = mirror > 0.5 ? sgn * h / solid : h / solid * 2.0 - 1.0;
	vec4 l = vec4(0.0);
	{
		float q = z * spin - t * 15.0;
		float qq = q / 41.667;
		float s1 = texture(nz_b, vec2(qq + seed, b * 0.060 + seed * 0.7)).r;
		float s2 = texture(nz_b, vec2(qq * 1.0 + 0.37, b * 0.066 + seed * 1.9)).r;
		float s3 = texture(nz_b, vec2(qq * 2.0 + seed * 1.3, b * 0.20)).r;
		float hv = b - 0.15;
		float hh = 0.70 - hv * hv * 1.0 + (s1 - 0.42) * 1.35 + (s3 - 0.45) * 0.28;
		hh *= smoothstep(1.05, 0.80, abs(b));
		vec3 c = cb_hot(min(hh, 1.0));
		float dv = b + 0.38;
		float d = 0.68 - dv * dv * 1.6 + (s2 - 0.46) * 1.7;
		c = mix(c, p_vio, cb_st(0.50, d));
		c = mix(c, p_ind, cb_st(0.60, d));
		float lg = 1.1 - abs(b - 0.74) / 0.24 + (s2 - 0.3) * 0.7 + (s3 - 0.5) * 0.3;
		c = mix(c, p_vio, cb_st(0.72, lg));
		c = mix(c, p_lav, cb_st(0.86, lg));
		c = mix(c, vec3(1.0), cb_st(1.2, lg));
		// 上沿被条纹咬毛、底边贴地是平的；快没的时候从条纹暗处烧穿
		float e = (mirror > 0.5 ? 1.0 - abs(b) : 1.0 - b) + (s3 - 0.5) * 0.45;
		float burn = (s1 * 0.6 + s3 * 0.5) - (1.0 - life) * 1.15;
		float a0 = cb_st(0.0, e) * cb_st(0.0, burn);
		c += p_yel * smoothstep(0.10, 0.0, burn) * step(0.001, 1.0 - life) * 0.6;
		l = vec4(c, a0);
	}
	// ---- 往上甩的刃 ----
	float vv = clamp((h - solid * 0.75) / max(1.0 - solid * 0.75, 0.01), 0.0, 1.0);
	float sw = UV.x * rep * 3.0 - sign(spin) * vv * 0.34 * (1.0 + 0.4 * vv);       // 越高越往后掠
	float n1 = textureLod(nz_b, vec2(vv * 0.30 - t * 0.55 + seed, sw * 1.0 + seed), 0.5).r;
	float n2 = textureLod(nz_b, vec2(vv * 0.50 - t * 0.9 + seed * 2.0, sw * 2.0 + 0.3), 0.5).r;
	float n = n1 * 0.68 + n2 * 0.40;
	float th = mix(0.30, 0.84, pow(vv, 0.8)) + (1.0 - life) * 0.6;
	float bl = cb_st(th, n) * step(h, 1.0) * step(solid * 0.6, h) * blades;
	float hi = cb_st(th + 0.14, n);
	float hue = texture(nz_a, vec2(UV.x * rep * 2.0 + seed, vv * 0.3)).r;
	vec3 bc = mix(mix(p_vio, p_mag, cb_st(0.50, hue)), p_cor, cb_st(0.0, 0.18 - vv));
	bc = mix(mix(p_ind, bc, 0.80), mix(p_lav, p_yel, cb_st(0.0, 0.14 - vv)), hi);
	vec3 col = mix(bc, l.rgb * mix(1.0, 1.25, smoothstep(0.75, 1.0, max(l.r, l.g))), l.a);
	float a = max(l.a, bl * 0.95);
	// 内壁：压暗一档，只留高光
	col = mix(mix(col, mix(p_crm, p_ind, 0.5), 0.62) * 0.78, col, face);
	col *= a;
	// 贴地 / 中线的一道白热 + 外面一层品红软光
	float base = mirror > 0.5 ? 0.0 : exp(-v * v / 0.0004);
	col += p_core * base * 0.8 * life * mix(0.4, 1.0, face);
	col += mix(p_mag, p_vio, 0.3) * exp(-max(h - solid, 0.0) * 6.0) * (1.0 - vv) * 0.16 * life * face;
	float nf = smoothstep(2.5, 14.0, length(VERTEX));
	ALBEDO = cb_tone(col) * nf;
	ALPHA = clamp(a, 0.0, 1.0) * nf;
}
