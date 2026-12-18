// 雷神的大雷印（lz_grand.sigil）：天上的雷穹 / 地上的雷阵 / 雷门，都是这一张，只换大小和朝向。
// 全是线：外环双线 + 一圈咒文 + {8/3} 星芒 + 八个小印 + 锯齿雷环 + 正中一道雷纹。各层自己的转速，正反着转。
// open 0 → 1 一层层画出来（外环沿着圈写过去）；fade 0 → 1 按噪声散掉；power = 亮度（打雷那一下顶一下）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float t = 0.0;
uniform float open = 1.0;
uniform float fade = 0.0;
uniform float power = 1.0;
uniform float spin = 1.0;
uniform float seed = 0.0;
uniform float veil = 0.25;        // 圈里垫一层多深的墨（亮地 / 亮天上靠它读得出线）
uniform float thin = 1.0;         // 线粗倍数（越大的印线越细）

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

// 一个咒文：几根笔画，取舍看种子
float glyph(vec2 q, float s) {
	float d = seg(q, vec2(-0.5, -0.8), vec2(-0.5 + floor(nc_hash(s) * 3.0) * 0.5, 0.8));
	float h2 = nc_hash(s + 1.7);
	d = min(d, seg(q, vec2(-0.6, 0.8 * (h2 * 2.0 - 1.0)), vec2(0.6, 0.8 * (h2 * 2.0 - 1.0))));
	if (nc_hash(s + 4.1) > 0.4) {
		d = min(d, seg(q, vec2(0.5, -0.8), vec2(0.5, 0.1)));
	}
	if (nc_hash(s + 6.3) > 0.5) {
		d = min(d, seg(q, vec2(-0.1, 0.1), vec2(0.6, 0.85)));
	}
	if (nc_hash(s + 9.9) > 0.6) {
		d = min(d, seg(q, vec2(-0.6, -0.75), vec2(0.5, -0.75)));
	}
	return d;
}

// 累加一条线：x = 实线，y = 光晕
vec2 ln_(float d, float w, float aa) {
	float a = abs(d);
	return vec2(1.0 - smoothstep(w, w + aa, a), exp(-a * 34.0 / max(thin, 0.2)));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float aa = fwidth(r) * 1.3 + 0.0006;
	if (r > 1.0) {
		discard;
	}
	float an = atan(p.y, p.x) / TAU + 0.5;
	float w = 0.006 * thin;
	vec2 hot = vec2(0.0);     // 白 / 亮那一路
	vec2 acc = vec2(0.0);     // 点缀色那一路
	float o1 = clamp(open * 2.2, 0.0, 1.0);
	float o2 = clamp(open * 2.2 - 0.6, 0.0, 1.0);
	float o3 = clamp(open * 2.2 - 1.2, 0.0, 1.0);
	// ---- 外环：沿着圈写过去
	float a1 = fract(an + t * 0.02 * spin + seed);
	float wr = smoothstep(0.0, 0.015, o1 * 1.02 - a1);
	hot += (ln_(r - 0.945, w * 1.5, aa) + ln_(r - 0.905, w * 0.6, aa) + ln_(r - 0.775, w, aa)) * wr;
	// 咒文
	float N = 44.0;
	float fa = fract(an + t * 0.035 * spin) * N;
	vec2 q = vec2((fract(fa) - 0.5) * 2.6, (r - 0.84) / 0.047);
	float gd = glyph(q, floor(fa) + seed * 13.0) * 0.047;
	hot += ln_(gd, w * 0.7, aa) * vec2(1.0, 0.35) * wr * step(abs(r - 0.84), 0.062);
	// ---- {8/3} 星芒（点缀色），反着转
	vec2 ps = nc_rot(p, -t * 0.16 * spin + seed * 3.0);
	float ds = 9.0;
	for (int i = 0; i < 8; i++) {
		float th = TAU * float(i) / 8.0;
		ds = min(ds, abs(dot(ps, vec2(cos(th), sin(th))) - 0.775 * 0.38268));
	}
	float star = step(r, 0.775) * step(r, 0.1 + 0.9 * o2);
	acc += ln_(ds, w * 0.75, aa) * vec2(1.0, 0.6) * star;
	// ---- 星角上的八个小印
	vec2 pv = nc_rot(p, -t * 0.16 * spin + seed * 3.0);
	float av = atan(pv.y, pv.x) / TAU * 8.0 + 0.5;
	av = (fract(av) - 0.5) / 8.0 * TAU;
	vec2 pn = r * vec2(cos(av), sin(av)) - vec2(0.665, 0.0);
	float ln2 = length(pn);
	hot += (ln_(ln2 - 0.062, w * 0.9, aa) + ln_(max(abs(pn.x), abs(pn.y)) - 0.026, w * 0.8, aa)) * vec2(1.0, 0.5) * o2 * step(ln2, 0.085);
	// ---- 锯齿雷环
	float zz = abs(fract(an * 24.0 - t * 0.5 * spin) - 0.5) * 2.0;
	hot += ln_((r - 0.455 - zz * 0.055) * 0.6, w * 0.8, aa) * o3;
	hot += ln_(r - 0.555, w * 0.6, aa) * o2;
	// 刻度
	float tk = abs(fract(an * 96.0 + t * 0.6 * spin) - 0.5);
	hot.x += step(0.40, tk) * step(abs(r - 0.578), 0.013) * o2 * 0.8;
	// ---- 正中的雷纹
	vec2 pb = p / 0.27;
	vec2 bp[6];
	bp[0] = vec2(0.18, -1.0);
	bp[1] = vec2(-0.52, 0.14);
	bp[2] = vec2(-0.06, 0.10);
	bp[3] = vec2(-0.22, 1.0);
	bp[4] = vec2(0.52, -0.22);
	bp[5] = vec2(0.06, -0.14);
	float db = 9.0;
	bool ins = false;
	int j = 5;
	for (int i = 0; i < 6; i++) {
		db = min(db, seg(pb, bp[i], bp[j]));
		if (((bp[i].y > pb.y) != (bp[j].y > pb.y)) && (pb.x < (bp[j].x - bp[i].x) * (pb.y - bp[i].y) / (bp[j].y - bp[i].y) + bp[i].x)) {
			ins = !ins;
		}
		j = i;
	}
	float bolt = ins ? 1.0 : 1.0 - smoothstep(0.0, aa / 0.27, db);
	acc += vec2(0.0, exp(-db * 7.0) * 0.7) * o3;
	hot.x = max(hot.x, bolt * o3);
	// ---- 散
	float nz = texture(nz_a, p * 0.6 + seed).r * 0.7 + texture(nz_a, p * 2.1 - seed).a * 0.3;
	float keep = 1.0 - smoothstep(nz - 0.06, nz + 0.06, fade * 1.3 - 0.12);
	float rimf = exp(-abs(nz - (fade * 1.3 - 0.12)) * 18.0) * step(0.001, fade) * step(fade, 0.98);
	float flick = 0.88 + 0.12 * nc_hash(nc_tick(t) + seed);
	float pw = power * flick;
	hot = min(hot, vec2(1.0, 1.3));
	acc = min(acc, vec2(1.0, 1.3));
	vec3 hc = mix(c_light.rgb, c_white.rgb, 0.55);
	float cov = max(hot.x, acc.x);
	vec3 lc = mix(c_acc.rgb, hc, hot.x / max(hot.x + acc.x, 0.001));
	vec3 col = lc * cov * (0.85 + 0.35 * pw);
	col += (c_body.rgb * hot.y * 0.5 + c_acc.rgb * acc.y * 0.34) * pw * (1.0 - cov);
	float vl = veil * (1.0 - smoothstep(0.9, 0.96, r)) * mix(0.55, 1.0, smoothstep(0.2, 0.9, r)) * o1;
	col += c_deep.rgb * vl * 0.4 * (1.0 - cov);
	col = col * keep + hc * rimf * cov;
	// 镜头贴近 / 穿过雷印时让开，不许糊住屏幕
	float nearf = smoothstep(3.0, 6.5, length(VERTEX));
	ALBEDO = col * nearf;
	ALPHA = clamp(max(cov, vl) * keep, 0.0, 1.0) * nearf;
}
