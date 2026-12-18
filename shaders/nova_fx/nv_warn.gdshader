// NovaFx 立体预警筒（开口圆筒，半径 1、高 0~1）：「这一圈、这个高度别待」。
// 不是一堵实墙：一圈往上长的细光丝（越接近打下来越密越亮）+ 底 / 顶各一道环线 + 腰上一圈符文带 + 很淡的一层危险色；
// fill 0 → 1：光丝从底往上长到顶（长满 = 打下来）。朝里的一面（背面）更淡，筒是通透的。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float fill = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float cols = 24.0;      // 光丝纹绕一圈重复几次（整数）
uniform float rim = 0.03;       // 环线粗细（占筒高的比例）

void fragment() {
	float v = UV.y;
	float top = fill;
	float under = 1.0 - smoothstep(top - 0.02, top + 0.02, v);
	// 光丝：长条纹竖过来用（纹理的 U = 筒的高度方向），往上流
	float s1 = texture(nz_b, vec2(v * 1.2 - t * 0.9 + seed, UV.x * cols * 0.25)).r;
	float s2 = texture(nz_b, vec2(v * 0.7 - t * 0.5 + seed * 2.0, UV.x * cols * 0.5 + 0.4)).r;
	float fil = smoothstep(0.42 - fill * 0.2, 0.8, s1 * 0.7 + s2 * 0.55) * under;
	// 顶上的前沿线 + 底线
	float front = exp(-nv_sq((v - top) / rim)) * step(0.001, fill);
	float base = exp(-nv_sq(v / rim));
	// 腰上的符文带
	float bandv = (v - 0.46) / 0.08;
	float rune = 0.0;
	if (bandv > 0.0 && bandv < 1.0 && v < top) {
		float ra = UV.x + t * 0.01;
		float n = floor(cols * 4.0);
		float cell = floor(ra * n);
		float h = nv_hash2(vec2(cell, seed));
		float fa = fract(ra * n);
		rune = step(0.4, h) * step(0.15, fa) * step(fa, 0.8) * step(0.2, bandv) * step(bandv, 0.25 + 0.55 * nv_hash(cell * 1.7));
	}
	float face = FRONT_FACING ? 1.0 : 0.45;
	float pulse = 0.6 + 0.4 * sin(t * (5.0 + 9.0 * fill));
	vec3 col = c_body.rgb * (fil * (0.5 + 0.5 * fill) + rune * 0.8) * face;
	col += c_hot.rgb * (base * 0.9 + fil * fill * 0.4) * face;
	col += c_core.rgb * front * 1.1 * face;
	col += c_deep.rgb * under * 0.10 * face;
	col *= pulse * 0.4 + 0.6;
	float a = under * 0.07 * face + (fil * 0.3 + rune * 0.4 + front * 0.5 + base * 0.4) * face;
	col *= gain;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a, 0.0, 1.0);
}
