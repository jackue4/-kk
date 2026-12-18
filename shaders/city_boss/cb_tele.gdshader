// 涩谷 Boss 的地面预警（贴地方片，半宽 1 = 判定半径）：地上要被撕开的一块 —— 冷的。
// 外圈是一圈错开的碎晶片（亮线）+ 一道细边；中间一颗四角裂星，慢慢转着张开，里面透出天裂的黑蓝；
// 危险色（绛红 → 珊瑚）从外圈往圆心合拢：合到中间 = 打下来（fill 1 那一下整圈亮黄）。
// kind：0 整枚 / 1 影子（头顶有东西砸下来：墨蓝的影 + 裂星 + 亮边）/ 2 只有外圈（标高度 / 标记）。lw = 线宽（占半径的比例）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float fill = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float kind = 0.0;
uniform float lw = 0.012;
uniform float appear = 1.0;
uniform float fade = 0.0;

float star(vec2 p, float R, float rot) {
	float c = cos(rot);
	float s = sin(rot);
	p = vec2(p.x * c - p.y * s, p.x * s + p.y * c);
	p = abs(p);
	float j = cb_saw((p.x - p.y) * 9.0 + seed) * 0.10;
	R = max(R, 0.03);
	return min(pow(pow(p.x / R + 1e-4, 0.52) + pow(p.y / R + 1e-4, 0.52), 1.0 / 0.52) - 1.0 + j, 30.0);      // < 0 在星里
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float an = atan(p.y, p.x) / 6.2831853 + 0.5;
	float aa = max(fwidth(r), 0.0015) * 1.2;
	float w = max(lw, aa * 0.8);
	vec3 col = vec3(0.0);
	float a = 0.0;
	// 外圈：14 片错开的碎晶，长短宽窄不一，慢慢转
	float cnt = 14.0;
	float ra = an + t * 0.020;
	float id = floor(ra * cnt);
	float fa = fract(ra * cnt);
	float h = cb_h1(id + seed);
	float ap = clamp(appear * 1.6 - h * 0.6, 0.0, 1.0);
	float r0 = 0.895 - 0.030 * h;
	float r1 = 0.955;
	float tilt = (fa - 0.5) * (0.05 + 0.05 * h) * (h > 0.5 ? 1.0 : -1.0);
	float rr = r + tilt;
	float gap = smoothstep(0.0, 0.02, fa - 0.05) * smoothstep(0.0, 0.02, 0.95 - fa);
	float plate = smoothstep(r0 - aa, r0 + aa, rr) * smoothstep(r1 + aa, r1 - aa, rr) * gap * ap;
	float plate_e = plate * (1.0 - smoothstep(r0 + w, r0 + w + aa * 2.0, rr) * smoothstep(r1 - w, r1 - w - aa * 2.0, rr));
	float ring = smoothstep(w * 1.2 + aa, w * 0.6, abs(r - 0.978)) * ap;
	float pulse = 0.5 + 0.5 * sin(t * (6.0 + 12.0 * fill));
	float full = step(1.0, fill);
	float inner = 1.0 - smoothstep(0.86 - aa, 0.86 + aa, r);
	vec3 danger = mix(p_cor, p_yel, full);
	if (kind < 1.5) {
		// 底：墨蓝压暗，读得出范围
		a = (kind > 0.5 ? 0.42 + 0.34 * fill : 0.42) * appear;
		col = p_ind * 0.22 * a;
		// 往里收的危险色：前沿是一圈被条纹咬毛的硬边
		float st1 = texture(nz_b, vec2(r * 0.55 + t * 0.35 + seed, an * 3.0)).r;
		float st2 = texture(nz_b, vec2(r * 0.9 + t * 0.6, an * 6.0 + 0.3)).r;
		float front = mix(0.90, 0.0, fill);
		float f = r - front + (st1 - 0.42) * 0.22 * (1.0 - full);
		float fl = cb_st(0.0, f) * step(0.001, fill) * step(r, 0.965);
		float lane = cb_st(0.50, st1 * 0.7 + st2 * 0.4);
		vec3 fc = mix(mix(p_crm, p_ind, 0.25) * 0.75, p_crm * 1.25, lane);
		fc = mix(fc, danger, cb_st(0.66, st1 * 0.7 + st2 * 0.4) * (0.55 + 0.45 * fill));
		float edge = smoothstep(0.05, 0.0, f) * fl;
		fc = mix(fc, mix(p_org, p_yel, pulse), cb_st(0.45, edge));
		float fk = kind > 0.5 ? 0.45 : 0.82;
		col = mix(col, fc * fk, fl * fk);
		a = mix(a, 1.0, fl * fk);
		// 裂星：跟着张开
		float R = 0.86 * (0.25 + 0.75 * smoothstep(0.0, 0.85, fill)) * appear;
		float s = star(p, R, 0.6 + t * 0.10 + seed);
		float sd = s * 0.22;                                // 大约的距离
		float in_s = cb_st(0.0, -s) * inner;
		float nb = texture(nz_a, p * 0.5 + vec2(seed, t * 0.05)).r;
		vec3 sc = mix(p_ind * 0.10, p_ind * 0.75, smoothstep(0.4, 0.8, nb)) + mix(p_mag, p_vio, 0.4) * smoothstep(0.62, 0.82, nb) * 0.6;
		sc += p_blu * exp(min(s, 0.0) * 9.0) * 0.5;
		col = mix(col, sc, in_s);
		a = max(a, in_s);
		float e2 = texture(nz_a, p * 1.6 + floor(t * 15.0) * 0.37).b;
		float el = exp(-abs(sd + (e2 - 0.4) * 0.012) / max(w * 0.9, 0.004)) * inner;
		col += mix(p_blu, vec3(1.0), clamp(el, 0.0, 1.0)) * el * (0.9 + 0.4 * pulse) * appear;
		a = max(a, el * 0.8 * appear);
	}
	// 外圈画在最上面
	vec3 pc = mix(p_vio * 0.9, p_cor, smoothstep(0.1, 0.8, fill));
	col = mix(col, mix(pc * 0.55, pc, pulse * 0.5), plate * (kind > 1.5 ? 0.5 : 0.85));
	a = max(a, plate * (kind > 1.5 ? 0.5 : 0.85));
	vec3 lc = mix(p_lav, p_yel, smoothstep(0.35, 1.0, fill));
	float ln = max(plate_e, ring);
	col = mix(col, lc * 1.15, ln);
	a = max(a, ln);
	// 打下来那一下：整圈亮
	col += p_org * full * (1.0 - fade) * (1.0 - fade) * 0.45 * inner * (1.0 - step(1.5, kind));
	float show = (1.0 - fade) * (1.0 - fade);
	ALBEDO = cb_tone(col) * show;
	ALPHA = clamp(a, 0.0, 1.0) * show;
}
