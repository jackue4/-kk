// 涩谷 Boss 的激光（cb_fx.gd 的 ray() / beam()；照参考图一）。开口圆筒：半径 1、高 0~1、UV.x 绕一圈、UV.y 沿炮身；zl = 炮长 ÷ 粗。
//   mode 0 光身：一条条硬边的光道（cb_lanes），亮侧永远朝上 / 朝左；炮口收细、越往外越粗，到头；
//   mode 1 剥离的刃：外面一圈紫 / 品红的长刃，从炮口起往外剥、往后甩，硬边；
//   mode 2 柔光：最外面一圈品红的软光；
//   mode 3 电索：细细一根靛蓝的索，蓝白电丝缠着跳（崩界时界钉拉着 Boss 的那几根）。
// k：0 一根线 → 1 全粗（粗细由脚本缩放，k 只管边上的毛和亮度）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform int mode = 0;
uniform float k = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float zl = 20.0;
uniform float gain = 1.0;
uniform float neck = 1.0;       // 1 = 炮口收细
uniform float foot = 0.0;       // 1 = 落地那头撑开一点
uniform float near_fade = 1.0;

varying float v_o;

void vertex() {
	float z = UV.y * zl;
	float nk = mix(1.0, mix(0.30, 1.0, smoothstep(0.0, 5.5, z)), neck);
	float ft = 1.0 + foot * 0.55 * smoothstep(3.0, 0.0, zl - z);
	v_o = 0.0;
	if (mode == 0) {
		float w = textureLod(nz_a, vec2(UV.x + seed, z * 0.03 - t * 1.1), 1.0).r;
		VERTEX.xz *= (0.94 + 0.14 * w) * nk * ft;
	} else if (mode == 1) {
		float n = textureLod(nz_a, vec2(UV.x + seed, z * 0.016 - t * 0.8), 2.0).r;
		float o = smoothstep(0.42, 0.85, n);
		v_o = o;
		VERTEX.xz *= (0.80 + o * 0.75) * mix(0.55, 1.0, smoothstep(0.0, 4.0, z)) * ft;
	} else if (mode == 2) {
		VERTEX.xz *= mix(0.6, 1.0, smoothstep(0.0, 4.0, z)) * ft;
	}
}

void fragment() {
	vec3 ax = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 side = cross(VIEW, ax);
	float endon = 1.0 - smoothstep(0.12, 0.5, length(side));
	side = normalize(side + vec3(1e-4, 0.0, 0.0));
	// 亮侧固定朝上偏左：换个方向看也不会左右翻
	side *= (side.y * 1.0 - side.x * 0.35) >= 0.0 ? 1.0 : -1.0;
	float lat = dot(normalize(NORMAL), side);
	float z = UV.y * zl;
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (mode == 0) {
		if (!FRONT_FACING) {
			discard;
		}
		float hot = exp(-z * 0.30) * neck + foot * exp(-(zl - z) * 0.55) + endon * 0.8;
		vec4 l = cb_lanes(z, lat, t * 21.0, seed, clamp(hot, 0.0, 1.2));
		a = l.a;
		float lum = max(l.r, l.g);
		col = l.rgb * mix(1.0, 1.28, smoothstep(0.75, 1.0, lum)) * a;
	} else if (mode == 1) {
		// 长刃：顺着炮身、微微斜着绕，头尖尾尖
		float run = z * 0.030 - t * 1.05;
		float n1 = texture(nz_b, vec2(run + seed, UV.x * 1.0 + z * 0.004 + seed)).r;
		float n2 = texture(nz_b, vec2(run * 1.7 + seed * 2.0, UV.x * 2.0 + 0.3)).r;
		float n = n1 * 0.72 + n2 * 0.30;
		float th = mix(0.90, 0.60, k) - v_o * 0.08 - 0.10 * exp(-z * 0.12);
		float b = cb_st(th, n);
		float hi = cb_st(th + 0.13, n);
		float hue = texture(nz_a, vec2(UV.x * 2.0 + seed, z * 0.012 - t * 0.3)).r;
		vec3 c1 = mix(p_vio, p_mag * 0.85, cb_st(0.52, hue));
		col = mix(mix(p_ind, c1, 0.75), mix(p_lav, c1, 0.25), hi);
		a = b * (FRONT_FACING ? 0.92 : 0.6) * (1.0 - endon) * smoothstep(0.0, 1.5, z) * smoothstep(0.0, 2.0, zl - z + foot * 4.0);
		col *= a;
	} else if (mode == 2) {
		if (!FRONT_FACING) {
			discard;
		}
		float f = 1.0 - abs(lat);
		float n = texture(nz_a, vec2(z * 0.02 - t * 0.9, lat * 0.15 + seed)).r;
		float g = f * f * (0.55 + 0.75 * n) * smoothstep(0.0, 3.0, z) * smoothstep(0.0, 1.5, zl - z + foot * 3.0);
		col = mix(p_mag, p_vio, 0.35) * g * 0.55 * k * (1.0 - endon * 0.8);
		a = g * 0.22 * k * (1.0 - endon);
		col += p_crm * a;
	} else {
		float f = 1.0 - abs(lat);
		float arc = texture(nz_a, vec2(UV.x + floor(t * 14.0) * 0.17 + seed, z * 0.045 - t * 1.3)).b;
		float arc2 = texture(nz_b, vec2(z * 0.05 - t * 2.4, UV.x * 1.0 + seed)).r;
		float el = smoothstep(0.42, 0.75, arc) + smoothstep(0.70, 0.9, arc2);
		a = smoothstep(0.0, 0.35, f) * 0.85;
		col = mix(p_ind * 0.6, p_vio, smoothstep(0.4, 0.8, arc2)) * a;
		col += mix(p_blu, p_ice, clamp(el, 0.0, 1.0)) * el * 0.8;
		// 两股绞着跳的亮丝（一拍一换），远处也看得见
		float tb = floor(t * 18.0);
		for (int i = 0; i < 2; i++) {
			float fi = float(i);
			float w1 = textureLod(nz_a, vec2(z * 0.035 + tb * 0.137 + fi * 0.4, fi * 0.31 + seed), 1.0).r - 0.5;
			float off = w1 * 2.6 + sin(z * 0.9 - t * 22.0 + fi * 3.14) * 0.28;
			float dl = abs(lat - clamp(off, -0.85, 0.85));
			float pulse = 0.65 + 0.6 * smoothstep(0.55, 0.75, textureLod(nz_a, vec2(z * 0.02 - t * 1.6, fi * 0.5), 1.0).r);
			col += (mix(p_ice, vec3(1.0), 0.6) * smoothstep(0.16, 0.05, dl) * 1.3 + p_blu * exp(-dl * 5.0) * 0.7) * pulse;
			a = max(a, smoothstep(0.16, 0.05, dl));
		}
		a *= k;
		col *= k;
	}
	// 贴到镜头跟前的那一截淡掉，不糊满屏
	float nf = mix(1.0, smoothstep(3.0, 12.0, length(VERTEX)), near_fade);
	ALBEDO = cb_tone(col * gain) * nf;
	ALPHA = clamp(a, 0.0, 1.0) * nf;
}
