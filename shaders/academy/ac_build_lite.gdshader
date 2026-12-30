shader_type spatial;
// PF-182：ac_build.gdshader 的弱显卡手机版，由 scripts/academy/ac_lite.gd 换上，桌面和中高档走不到。样子和原版一样，参数名、花样编号也一样，改一边要改另一边。
// 省在哪：环境光和雾自己算（hb_air.gdshaderinc），不走引擎取天空贴图那一套；颜色全用半精度；抹边用一次钳位代替两段平滑；
// 两个方向的格线一起算；六芒星按对称折到一个扇区里，不再转六圈。
render_mode cull_back, ambient_light_disabled, specular_disabled;
#include "res://shaders/city/hb_air.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float neon_k = 1.0;
uniform vec3 sky_hi = vec3(0.72, 0.88, 1.0);
uniform vec3 sky_lo = vec3(0.36, 0.62, 0.98);
uniform vec3 far_tint = vec3(0.70, 0.83, 0.97);
uniform vec3 sea_tint = vec3(0.9, 0.95, 1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float sway = 0.0;

varying highp vec3 wpos;
varying mediump vec3 wnrm;
varying flat mediump vec2 kp;       // x 花样编号，y 花样参数

float h21(highp vec2 p) {
	ivec2 q = ivec2(floor(p));
	int n = q.x * 374761393 + q.y * 668265263;
	n = (n ^ (n >> 13)) * 1274126177;
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0;
}

// 两个方向的格线，取深的那条。w = 半宽（格），远了淡掉
mediump float grid(highp vec2 x, mediump vec2 w) {
	mediump vec2 fw = max(fwidth(x), vec2(1e-3));
	mediump vec2 d = abs(fract(x - 0.5) - 0.5);
	mediump vec2 l = clamp((w - d) / (fw * 1.3) + 1.0, 0.0, 1.0) * clamp((0.5 - fw) * 3.1, 0.0, 1.0);
	return max(l.x, l.y);
}

mediump float ln(highp float x, mediump float w) {
	mediump float fw = max(fwidth(x), 1e-3);
	mediump float d = abs(fract(x - 0.5) - 0.5);
	return clamp((w - d) / (fw * 1.3) + 1.0, 0.0, 1.0) * clamp((0.5 - fw) * 3.1, 0.0, 1.0);
}

// 一道 a～b 的带子，边上抹一个像素。fw 由外面给，同一个量的几道带子只求一次导数
mediump float strip(mediump float x, mediump float a, mediump float b, mediump float fw) {
	return clamp((min(x - a, b - x) / fw) * 0.5 + 0.5, 0.0, 1.0);
}

mediump float edge(mediump float x, mediump float a, mediump float fw) {
	return clamp((x - a) / fw * 0.5 + 0.5, 0.0, 1.0);
}

void vertex() {
	kp = UV2;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (sway > 0.0 && UV2.x > 11.5 && UV2.x < 12.5) {
		float k = sway * clamp(VERTEX.y - 2.0, 0.0, 4.0) * 0.03;
		VERTEX.x += sin(TIME * 1.1 + wpos.x * 0.35 + VERTEX.y) * k;
		VERTEX.z += cos(TIME * 0.9 + wpos.z * 0.35 + VERTEX.y) * k;
	}
}

void fragment() {
	int k = int(kp.x + 0.5);
	mediump float prm = kp.y;
	mediump vec3 base = COLOR.rgb;
	mediump vec3 c = base;
	mediump vec3 em = vec3(0.0);
	highp vec2 uv = UV;
	if (k == 0) {
		// 大多数构件是素色，先走
	} else if (k == 1) {
		highp vec2 q = uv / max(prm, 0.5);
		highp vec2 id = floor(q);
		mediump float chk = mod(id.x + id.y, 2.0);
		mediump vec2 fw = fwidth(q);
		mediump float wide = max(fw.x, fw.y);
		c *= 1.0 - 0.030 * chk * clamp((0.6 - wide) * 2.5, 0.0, 1.0) - 0.015 * h21(id);
		c = mix(c, c * vec3(0.78, 0.83, 0.93), grid(q, vec2(0.018)) * 0.75);
		c = mix(c, vec3(0.62, 0.74, 0.96), grid(q / 6.0, vec2(0.012)) * 0.8);
	} else if (k == 14) {
		highp float row = uv.y / 1.1;
		highp float col = uv.x / 2.2 + 0.5 * mod(floor(row), 2.0);
		c = mix(c, c * vec3(0.86, 0.89, 0.96), max(ln(row, 0.018), ln(col, 0.010)) * 0.7);
	} else if (k == 2) {
		mediump float big = step(5.5, prm) * (1.0 - step(7.5, prm));
		bool town = prm > 7.5;
		if (town) {
			uv = vec2((abs(wnrm.x) > 0.5 ? wpos.z : wpos.x) / 5.5, wpos.y / 6.0);
		}
		highp vec2 id = floor(uv);
		mediump vec2 f = uv - id;
		mediump float m = mix(0.07, 0.26, big);
		mediump vec2 fw = max(fwidth(uv), vec2(1e-3));
		mediump vec2 ed = clamp((min(f - m, 1.0 - m - f) / fw) * 0.5 + 0.5, 0.0, 1.0);
		mediump float far = smoothstep(0.35, 0.9, max(fw.x, fw.y));
		mediump float pane = mix(ed.x * ed.y, (1.0 - 2.0 * m) * (1.0 - 2.0 * m), far);
		mediump float r = h21(id + vec2(prm * 13.0, prm * 7.0));
		if (town) {
			// 远城：白天只比天深一点，夜里窗户亮
			mediump vec3 frame = mix(far_tint * vec3(0.80, 0.86, 0.95), far_tint * 0.62, night);
			mediump vec3 pc = mix(frame * 1.08, mix(frame * 0.9, mix(vec3(1.0, 0.85, 0.55), vec3(0.55, 0.9, 1.0), step(0.7, r)), step(0.55, r)), night);
			c = mix(frame, pc, abs(wnrm.y) > 0.5 ? 0.0 : pane);
			em = mix(c, sea_tint, 1.0 - smoothstep(-70.0, 10.0, wpos.y));
			c = vec3(0.0);
		} else {
			mediump float s = fract((uv.x + uv.y * 0.75) * 0.32 + r * 0.37);
			mediump float sw = max(fwidth(uv.x + uv.y * 0.75) * 0.32, 1e-3);
			mediump float st = max(strip(s, 0.10, 0.26, sw), strip(s, 0.32, 0.37, sw));
			mediump vec3 gl = mix(mix(sky_lo, sky_hi, f.y * 0.75 + 0.15), vec3(1.0), st * 0.42 * (1.0 - night * 0.7));
			mediump float lit = mix(step(0.42, r) * night, 0.58 * night, far);
			mediump vec3 warm = mix(vec3(1.0, 0.82, 0.48), vec3(0.62, 0.92, 1.0), step(0.86, r));
			mediump vec3 pc = mix(mix(gl, vec3(0.13, 0.17, 0.40), night), warm, lit);
			c = mix(big > 0.5 ? base : vec3(0.93, 0.96, 1.0), pc, pane);
			em = pc * pane * (lit * 1.05 + (1.0 - night) * 0.28);
			c *= 1.0 - pane * lit * 0.8;
		}
	} else if (k == 3) {
		highp vec2 q = uv / (prm < 1.5 ? vec2(1.4, 1.8) : (prm < 2.5 ? vec2(2.2, 3.6) : vec2(1.5, 1.6)));
		mediump vec3 gl = mix(base * 0.82, base * 1.12 + 0.10, fract(uv.y * 0.25));
		highp float sx = (uv.x + uv.y * 0.8) * 0.16;
		mediump float s = fract(sx);
		mediump float sw = max(fwidth(sx), 1e-3);
		gl = mix(gl, vec3(1.0), max(strip(s, 0.15, 0.30, sw), strip(s, 0.36, 0.40, sw)) * 0.5 * (1.0 - 0.6 * night));
		mediump float l = grid(q, vec2(0.025));
		mediump float inside = night * 0.9;
		c = mix(gl, vec3(0.95, 0.97, 1.0), l * 0.9);
		em = mix(gl * 0.22, mix(vec3(1.0, 0.88, 0.60), base, prm > 3.5 ? 0.8 : 0.25), inside) * (1.0 - l);
		c *= 1.0 - inside * 0.75 * (1.0 - l);
	} else if (k == 4) {
		mediump float nk = prm > 0.5 && prm < 1.5 ? -0.12 : 0.42;
		mediump float fc = prm > 1.5 ? mix(0.78, 1.0, step(0.0, sin(atan(wnrm.x, wnrm.z) * 4.0 + 0.4))) : 1.0;
		em = c * (0.96 + nk * night) * neon_k * fc;
		c = vec3(0.0);
	} else if (k == 5) {
		mediump float n = texture(noise_tex, wpos.xz * 0.021).r * 0.65 + texture(noise_tex, wpos.xz * 0.083 + 0.4).r * 0.35;
		mediump float fw = max(fwidth(n), 1e-3);
		c = mix(c, c * vec3(0.84, 0.94, 0.86), edge(n, 0.50, fw));
		c = mix(c, min(base * vec3(1.10, 1.06, 0.92), vec3(1.0)), 1.0 - edge(n, 0.36, fw));
	} else if (k == 6) {
		highp vec2 q = uv / max(prm, 0.4);
		highp vec2 id = floor(q);
		mediump vec2 f = q - id;
		mediump vec2 fw = max(fwidth(q), vec2(1e-3));
		mediump float fade = clamp((0.2 - max(fw.x, fw.y)) * 7.1, 0.0, 1.0);
		c = mix(c, c * vec3(0.76, 0.82, 0.94), grid(q, vec2(0.012, 0.016)) * 0.8);
		mediump float tag = step(0.72, h21(id + 3.0)) * strip(f.x, 0.10, 0.34, fw.x) * strip(f.y, 0.12, 0.20, fw.y);
		c = mix(c, vec3(0.40, 0.56, 0.92), tag * 0.8 * fade);
	} else if (k == 7) {
		highp vec2 p = (abs(prm) > 1.0 ? wpos.xz - vec2(prm, -28.0) : wpos.xz) * 0.62;
		highp float r = length(p);
		highp float a = atan(p.x, -p.y) / 6.2831853;
		mediump float fr = max(fwidth(r), 1e-3);
		mediump float fa = fr / (6.2831853 * max(r, 0.5));      // 角度在正北有接缝，导数用半径的换算
		highp float rr = r / 2.3;
		mediump float seg = floor(max(6.0, 8.0 * ceil(rr / 1.5)));
		highp float as = a * seg;
		mediump float fs = max(fa * seg, 1e-3);
		mediump float ds = abs(fract(as - 0.5) - 0.5);
		mediump float cut = clamp((0.024 * seg / max(r, 1.0) - ds) / (fs * 1.3) + 1.0, 0.0, 1.0) * clamp((0.5 - fs) * 3.1, 0.0, 1.0) * step(2.0, r);
		c = mix(c, c * vec3(0.80, 0.85, 0.94), max(ln(rr, 0.016), cut) * 0.55);
		c *= 1.0 - 0.028 * mod(floor(rr) + floor(as), 2.0);
		mediump float ringd = strip(r, 15.2, 19.2, fr);
		c = mix(c, vec3(0.80, 0.87, 0.98), ringd);
		c = mix(c, vec3(0.70, 0.80, 0.97), ringd * step(0.5, fract(a * 36.0)) * clamp((0.4 - fa * 36.0) * 3.3, 0.0, 1.0));
		mediump float navy = strip(r, 22.0, 22.6, fr) + strip(r, 14.6, 15.2, fr) + strip(r, 19.2, 19.5, fr) + strip(r, 7.6, 8.0, fr);
		c = mix(c, vec3(0.20, 0.34, 0.78), min(navy, 1.0));
		mediump float g = strip(r, 20.2, 20.5, fr) + strip(r, 13.9, 14.1, fr) + strip(r, 8.5, 8.65, fr);
		if (r > 7.06 && r < 13.9) {
			// 六条边关于圆心对称：把点折到离它最近那条边的法线旁边，只看最近的两条
			mediump float t = abs(fract(a * 6.0) - 0.5) * 1.0471976;
			mediump float d1 = r * cos(t);
			mediump float d2 = r * cos(1.0471976 - t);
			g += max(strip(d1, 6.86, 7.06, fr), strip(d2, 6.86, 7.06, fr));
		}
		mediump float dt = abs(fract(a * 72.0 - 0.5) - 0.5);
		mediump float ft = max(fa * 72.0, 1e-3);
		mediump float tick = clamp((0.10 - dt) / (ft * 1.3) + 1.0, 0.0, 1.0) * clamp((0.5 - ft) * 3.1, 0.0, 1.0);
		g = clamp(g + tick * strip(r, 20.5, 21.0 + 0.6 * step(0.8, 1.0 - fract(a * 12.0 + 0.04)), fr), 0.0, 1.0);
		if (g > 0.0) {
			mediump float wave = exp(-abs(r - fract(TIME * 0.10) * 26.0) * 0.9);
			mediump vec3 gc = mix(vec3(0.18, 0.62, 1.0), vec3(0.22, 0.95, 1.0), 0.5 + 0.5 * sin(a * 12.566 + TIME * 0.4));
			c = mix(c, gc, g);
			em = gc * g * (0.35 + 0.55 * night + 0.7 * wave);
		}
	} else if (k == 8) {
		if (prm > 0.5) {
			mediump float n = texture(noise_tex, vec2(uv.x * 0.22, uv.y * 0.05 + TIME * 0.32)).r * 0.6 + texture(noise_tex, vec2(uv.x * 0.55, uv.y * 0.09 + TIME * 0.5)).r * 0.4;
			c = mix(c, vec3(0.93, 0.98, 1.0), smoothstep(0.52, 0.55, n));
			c = mix(c, vec3(0.42, 0.70, 0.98), 1.0 - smoothstep(0.38, 0.41, n));
		} else {
			highp vec2 q = wpos.xz * 0.045;
			mediump float n = texture(noise_tex, q + vec2(TIME * 0.02, TIME * 0.013)).r * 0.5 + texture(noise_tex, q * 1.9 - vec2(TIME * 0.017, -TIME * 0.02)).r * 0.5;
			mediump float fw = max(fwidth(n), 1e-3);
			c = mix(c, vec3(0.36, 0.68, 0.98), edge(n, 0.50, fw) * 0.7);
			c = mix(c, vec3(0.92, 0.98, 1.0), smoothstep(0.012, 0.006, abs(n - 0.60)) + (1.0 - edge(n, 0.30, fw)) * 0.8);
		}
		em = c * mix(0.30, 0.22, night);
	} else if (k == 9) {
		mediump float n = texture(noise_tex, vec2(wpos.x + wpos.z, wpos.y * 2.0) * 0.02).r;
		mediump float y = wpos.y * 0.16 + n * 1.6;
		c *= 1.0 - 0.10 * step(0.55, fract(y)) - 0.05 * step(0.5, n);
	} else if (k == 10) {
		mediump float d = abs(uv.y - 0.5);
		highp float ux = uv.x * 0.42;
		mediump float fw = max(fwidth(ux), 1e-3);
		mediump float m = strip(fract(ux - TIME * 0.7 + d * 1.1), 0.10, 0.40, fw) * clamp((0.44 - d) * 25.0, 0.0, 1.0) * clamp((0.5 - fw) * 2.9, 0.0, 1.0);
		c = mix(mix(vec3(0.93, 0.95, 0.98), base, 0.16), base, m);
		em = base * m * (0.35 + 0.6 * night);
	} else if (k == 11) {
		c = mix(c, vec3(1.0), step(0.5, fract(uv.x / max(prm, 0.2) * 0.5)));
	} else if (k == 12) {
		highp vec3 wp = wpos * (prm > 0.5 ? 0.55 : 0.30);
		mediump float n = texture(noise_tex, wp.xy + wp.z * 0.37).r * 0.5 + texture(noise_tex, wp.zy * 1.7 + 0.3).r * 0.5;
		mediump float fw = max(fwidth(n), 1e-3) * 0.8;
		c = mix(c, c * vec3(0.95, 0.89, 0.96), edge(n, 0.56, fw));
		c = mix(c, min(c * 1.05 + 0.02, vec3(1.0)), 1.0 - edge(n, 0.38, fw));
	} else if (k == 13) {
		highp float row = uv.y / 0.55;
		highp float col = uv.x / 0.8 + 0.5 * mod(floor(row), 2.0);
		mediump float fw = max(fwidth(row), fwidth(uv.x / 0.8));
		mediump float fade = clamp((0.6 - fw) * 2.5, 0.0, 1.0);
		if (fade > 0.0) {
			c *= 1.0 + (h21(vec2(floor(col), floor(row))) - 0.5) * 0.16 * fade;
			c = mix(c, c * 0.72, max(ln(row, 0.07), ln(col, 0.03) * 0.6) * fade);
			c = mix(c, c * 1.18, strip(fract(row), 0.06, 0.16, max(fw, 1e-3)) * 0.5 * fade);
		}
	} else if (k == 15) {
		mediump float t = TIME * 0.5 + prm * 3.1;
		mediump vec3 sc = mix(base, mix(base, mix(vec3(1.0), COLOR.gbr, 0.35), 0.55), step(0.5, fract((uv.x + uv.y) * 0.35 + t * 0.3)));
		mediump float bar = step(fract(uv.y * 3.0), 0.55) * step(uv.x, 0.4 + 1.6 * h21(vec2(floor(uv.y * 3.0), floor(t * 1.5) + prm)));
		em = mix(sc, vec3(1.0), bar * 0.55) * (0.85 + 0.35 * night);
		c = vec3(0.0);
	}
	ALBEDO = c;
	EMISSION = em;
	ROUGHNESS = 1.0;
	AIR_END
}

// 和 ac_light.gdshaderinc 同一个式子，半精度
void light() {
	mediump float ndl = dot(NORMAL, LIGHT);
	mediump vec3 lc = LIGHT_COLOR * (1.0 / (PI * PI));
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += lc * (PI / 1.2 * step(0.06, ndl) * clamp((ATTENUATION - 0.45) * 10.0, 0.0, 1.0));
	} else {
		DIFFUSE_LIGHT += lc * (ATTENUATION * clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * 0.45);
	}
}
