shader_type spatial;
// 超能学院大厅的建筑 / 地面 / 树：一份着色器画全部（少换材质）。明暗用游戏里三渲二共用的 cel_light（每盏平行光只有亮 / 不亮两档），
// 花样按顶点的 UV2.x（kind）分：和 _tasks/academy/geo.py 里的编号一一对应。颜色都是屏幕色（sRGB），Forward+ 里转线性、兼容渲染器直接用。
// 所有细线都按屏幕导数抹开、远了淡掉：不闪、不起摩尔纹。
render_mode cull_back;
#include "res://shaders/academy/ac_light.gdshaderinc"

uniform float night : hint_range(0.0, 1.0) = 0.0;      // 0 白天 → 1 夜里：窗户亮灯、霓虹更亮
uniform float neon_k = 1.0;                            // 霓虹总亮度
uniform vec3 sky_hi = vec3(0.72, 0.88, 1.0);           // 玻璃里映的天（上 / 下）
uniform vec3 sky_lo = vec3(0.36, 0.62, 0.98);
uniform vec3 far_tint = vec3(0.70, 0.83, 0.97);        // 远城的雾色
uniform vec3 sea_tint = vec3(0.9, 0.95, 1.0);            // 远城脚下的云海
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float sway = 0.0;                              // 树：风里轻轻晃

varying vec3 wpos;
varying vec3 wnrm;
varying flat float kind;
varying flat float prm;

vec3 C(vec3 s) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return s;
#else
	return pow(max(s, vec3(0.0)), vec3(2.2));
#endif
}

float h21(vec2 p) {
	// 整数哈希：两档渲染器一样
	ivec2 q = ivec2(floor(p));
	int n = q.x * 374761393 + q.y * 668265263;
	n = (n ^ (n >> 13)) * 1274126177;
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0;
}

// 格线：x 的单位是格，w = 半宽（格）。远处（一格不到几个像素）淡成没有
float ln(float x, float w) {
	float fw = max(fwidth(x), 1e-5);
	float d = abs(fract(x - 0.5) - 0.5);
	return (1.0 - smoothstep(w, w + fw * 1.3, d)) * (1.0 - smoothstep(0.18, 0.5, fw));
}

float band(float x, float a, float b) {
	float fw = max(fwidth(x), 1e-5);
	return smoothstep(a - fw, a + fw, x) * (1.0 - smoothstep(b - fw, b + fw, x));
}

void vertex() {
	kind = UV2.x;
	prm = UV2.y;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (sway > 0.0 && kind > 11.5 && kind < 12.5) {
		float k = sway * clamp(VERTEX.y - 2.0, 0.0, 4.0) * 0.03;
		VERTEX.x += sin(TIME * 1.1 + wpos.x * 0.35 + VERTEX.y) * k;
		VERTEX.z += cos(TIME * 0.9 + wpos.z * 0.35 + VERTEX.y) * k;
	}
}

// 一块玻璃：上下渐变 + 斜着的两道高光（动画里窗户的画法）
vec3 glass(vec2 uv, float id) {
	vec3 c = mix(sky_lo, sky_hi, clamp(fract(uv.y) * 0.75 + 0.15, 0.0, 1.0));
	float s = fract((uv.x + uv.y * 0.75) * 0.32 + id * 0.37);
	float st = max(band(s, 0.10, 0.26), band(s, 0.32, 0.37));
	return mix(c, vec3(1.0), st * 0.42 * (1.0 - night * 0.7));
}

void fragment() {
	int k = int(kind + 0.5);
	vec3 c = COLOR.rgb;
	vec3 em = vec3(0.0);
	vec2 uv = UV;
	if (k == 1) {
		// 铺地：大方砖 + 隔砖深浅 + 缝
		vec2 q = uv / max(prm, 0.5);
		vec2 id = floor(q);
		float chk = mod(id.x + id.y, 2.0);
		c *= 1.0 - 0.030 * chk * (1.0 - smoothstep(0.2, 0.6, max(fwidth(q.x), fwidth(q.y)))) - 0.015 * h21(id);
		c = mix(c, c * vec3(0.78, 0.83, 0.93), max(ln(q.x, 0.018), ln(q.y, 0.018)) * 0.75);
		// 大格（四块一组）的蓝线
		vec2 q4 = q / 6.0;
		c = mix(c, vec3(0.62, 0.74, 0.96), max(ln(q4.x, 0.012), ln(q4.y, 0.012)) * 0.8);
	} else if (k == 2) {
		// 窗格
		float big = step(5.5, prm) * (1.0 - step(7.5, prm));
		if (prm > 7.5) {
			float u = abs(wnrm.x) > 0.5 ? wpos.z : wpos.x;
			uv = vec2(u / 5.5, wpos.y / 6.0);
		}
		vec2 id = floor(uv);
		vec2 f = fract(uv);
		float m = mix(0.07, 0.26, big);
		vec2 fw = max(fwidth(uv), vec2(1e-5));
		vec2 ed = smoothstep(vec2(m) - fw, vec2(m) + fw, f) * (1.0 - smoothstep(vec2(1.0 - m) - fw, vec2(1.0 - m) + fw, f));
		float far = smoothstep(0.35, 0.9, max(fw.x, fw.y));
		float pane = mix(ed.x * ed.y, (1.0 - 2.0 * m) * (1.0 - 2.0 * m), far);
		float r = h21(id + vec2(prm * 13.0, prm * 7.0));
		vec3 gl = glass(uv, r);
		float lit = step(0.42, r) * night;
		vec3 warm = mix(vec3(1.0, 0.82, 0.48), vec3(0.62, 0.92, 1.0), step(0.86, r));
		vec3 dark = mix(gl, vec3(0.13, 0.17, 0.40), night);
		lit = mix(lit, 0.58 * night, far);
		vec3 pc = mix(dark, warm, lit);
		vec3 frame = big > 0.5 ? COLOR.rgb : vec3(0.93, 0.96, 1.0);
		if (prm > 7.5) {
			if (abs(wnrm.y) > 0.5) {
				pane = 0.0;
			}
			// 远城：整栋是天色的剪影，白天只比天深一点，夜里窗户亮
			frame = mix(far_tint * vec3(0.80, 0.86, 0.95), far_tint * 0.62, night);
			pc = mix(frame * 1.08, mix(frame * 0.9, mix(vec3(1.0, 0.85, 0.55), vec3(0.55, 0.9, 1.0), step(0.7, r)), step(0.55, r)), night);
			c = mix(frame, pc, pane);
			c = mix(c, sea_tint, 1.0 - smoothstep(-70.0, 10.0, wpos.y));
			em = c;
			c = vec3(0.0);
		} else {
			c = mix(frame, pc, pane);
			em = pc * pane * (lit * 1.05 + (1.0 - night) * 0.28);
			c *= 1.0 - pane * lit * 0.8;
		}
	} else if (k == 3) {
		// 玻璃幕墙：细窗棂 + 连着几格的斜高光
		vec2 q = uv / (prm < 1.5 ? vec2(1.4, 1.8) : (prm < 2.5 ? vec2(2.2, 3.6) : vec2(1.5, 1.6)));
		vec3 gl = mix(COLOR.rgb * 0.82, COLOR.rgb * 1.12 + 0.10, clamp(fract(uv.y * 0.25) , 0.0, 1.0));
		float s = fract((uv.x + uv.y * 0.8) * 0.16);
		gl = mix(gl, vec3(1.0), max(band(s, 0.15, 0.30), band(s, 0.36, 0.40)) * 0.5 * (1.0 - 0.6 * night));
		float l = max(ln(q.x, 0.025), ln(q.y, 0.025));
		float inside = night * 0.9;
		c = mix(gl, vec3(0.95, 0.97, 1.0), l * 0.9);
		em = mix(gl * 0.22, mix(vec3(1.0, 0.88, 0.60), COLOR.rgb, prm > 3.5 ? 0.8 : 0.25), inside) * (1.0 - l);
		c *= 1.0 - inside * 0.75 * (1.0 - l);
	} else if (k == 4) {
		// 霓虹：不吃光；夜里超过 1 交给辉光
		// prm 1 = 夜里不加亮（钟面），2 = 切面（超能核心的晶体）
		float nk = prm > 0.5 && prm < 1.5 ? -0.12 : 0.42;
		float fc = prm > 1.5 ? mix(0.78, 1.0, step(0.0, sin(atan(wnrm.x, wnrm.z) * 4.0 + 0.4))) : 1.0;
		em = c * (0.96 + nk * night) * neon_k * fc;
		c = vec3(0.0);
	} else if (k == 5) {
		// 草：三档平涂的大色块
		float n = texture(noise_tex, wpos.xz * 0.021).r * 0.65 + texture(noise_tex, wpos.xz * 0.083 + 0.4).r * 0.35;
		float fw = max(fwidth(n), 1e-4);
		c = mix(c, c * vec3(0.84, 0.94, 0.86), smoothstep(0.50 - fw, 0.50 + fw, n));
		c = mix(c, min(COLOR.rgb * vec3(1.10, 1.06, 0.92), vec3(1.0)), 1.0 - smoothstep(0.36 - fw, 0.36 + fw, n));
	} else if (k == 6) {
		// 装甲板：板缝 + 零星的小嵌块
		vec2 q = uv / max(prm, 0.4);
		vec2 id = floor(q);
		float l = max(ln(q.x, 0.012), ln(q.y, 0.016));
		float fade = 1.0 - smoothstep(0.06, 0.2, max(fwidth(q.x), fwidth(q.y)));
		vec2 f = fract(q);
		float tag = step(0.72, h21(id + 3.0)) * band(f.x, 0.10, 0.34) * band(f.y, 0.12, 0.20);
		c = mix(c, c * vec3(0.76, 0.82, 0.94), l * 0.8);
		c = mix(c, vec3(0.40, 0.56, 0.92), tag * 0.8 * fade);
	} else if (k == 7) {
		// 集结广场的大阵：同心环 + 六芒星 + 刻度 + 往外扩的一圈亮
		vec2 p = wpos.xz * 0.62;        // 花样按半径 23 米画的，广场现在 37 米
		if (abs(prm) > 1.0) {
			p = (wpos.xz - vec2(prm, -28.0)) * 0.62;
		}
		float r = length(p);
		float a = atan(p.x, -p.y) / 6.2831853;
		vec3 base = c;
		// 地砖：环向 + 径向缝
		float rr = r / 2.3;
		float seg = floor(max(6.0, 8.0 * ceil(rr / 1.5)));
		c = mix(c, c * vec3(0.80, 0.85, 0.94), max(ln(rr, 0.016), ln(a * seg, 0.02 * seg / max(r, 1.0) * 1.2) * step(2.0, r)) * 0.55);
		c *= 1.0 - 0.028 * mod(floor(rr) + floor(a * seg), 2.0);
		// 深蓝底的一圈
		float ringd = band(r, 15.2, 19.2);
		c = mix(c, vec3(0.80, 0.87, 0.98), ringd);
		float blk = step(0.5, fract(a * 36.0));
		c = mix(c, vec3(0.70, 0.80, 0.97), ringd * blk * (1.0 - smoothstep(0.1, 0.4, fwidth(a * 36.0))));
		float navy = band(r, 22.0, 22.6) + band(r, 14.6, 15.2) + band(r, 19.2, 19.5) + band(r, 7.6, 8.0);
		c = mix(c, vec3(0.20, 0.34, 0.78), clamp(navy, 0.0, 1.0));
		// 发光线：环、六芒星、刻度
		float g = band(r, 20.2, 20.5) + band(r, 13.9, 14.1) + band(r, 8.5, 8.65);
		float star = 0.0;
		for (int i = 0; i < 6; i++) {
			float t = 1.0471976 * float(i) + 0.5235988;
			float d = dot(p, vec2(sin(t), cos(t)));
			star = max(star, band(d, 6.86, 7.06));
		}
		g += star * step(r, 13.9) * step(7.06, r);
		float tick = ln(a * 72.0, 0.10) * band(r, 20.5, 21.0 + 0.6 * step(0.8, 1.0 - fract(a * 12.0 + 0.04)));
		g = clamp(g + tick, 0.0, 1.0);
		float w = fract(TIME * 0.10) * 26.0;
		float wave = exp(-abs(r - w) * 0.9);
		vec3 gc = mix(vec3(0.18, 0.62, 1.0), vec3(0.22, 0.95, 1.0), 0.5 + 0.5 * sin(a * 12.566 + TIME * 0.4));
		c = mix(c, gc, g);
		em = gc * g * (0.35 + 0.55 * night + 0.7 * wave);
	} else if (k == 8) {
		// 水：平涂 + 一道道硬边的亮纹；prm = 1 是瀑布
		if (prm > 0.5) {
			float n = texture(noise_tex, vec2(uv.x * 0.22, uv.y * 0.05 + TIME * 0.32)).r * 0.6 + texture(noise_tex, vec2(uv.x * 0.55, uv.y * 0.09 + TIME * 0.5)).r * 0.4;
			c = mix(c, vec3(0.93, 0.98, 1.0), smoothstep(0.52, 0.55, n));
			c = mix(c, vec3(0.42, 0.70, 0.98), 1.0 - smoothstep(0.38, 0.41, n));
		} else {
			vec2 q = wpos.xz * 0.045;
			float n = texture(noise_tex, q + vec2(TIME * 0.02, TIME * 0.013)).r * 0.5 + texture(noise_tex, q * 1.9 - vec2(TIME * 0.017, -TIME * 0.02)).r * 0.5;
			float fw = fwidth(n);
			c = mix(c, vec3(0.36, 0.68, 0.98), smoothstep(0.50 - fw, 0.50 + fw, n) * 0.7);
			c = mix(c, vec3(0.92, 0.98, 1.0), smoothstep(0.012, 0.006, abs(n - 0.60)) + (1.0 - smoothstep(0.30 - fw, 0.30 + fw, n)) * 0.8);
		}
		em = c * mix(0.30, 0.22, night);
	} else if (k == 9) {
		// 岛底的石头：横着的层 + 两档
		float n = texture(noise_tex, vec2(wpos.x + wpos.z, wpos.y * 2.0) * 0.02).r;
		float y = wpos.y * 0.16 + n * 1.6;
		c *= 1.0 - 0.10 * step(0.55, fract(y)) - 0.05 * step(0.5, n);
	} else if (k == 10) {
		// 往门里跑的箭头
		float d = abs(uv.y - 0.5);
		float t = fract(uv.x * 0.42 - TIME * 0.7 + d * 1.1);
		float m = band(t, 0.10, 0.40) * (1.0 - smoothstep(0.40, 0.44, d));
		vec3 bc = mix(vec3(0.93, 0.95, 0.98), COLOR.rgb, 0.16);
		float fadek = 1.0 - smoothstep(0.15, 0.5, fwidth(uv.x * 0.42));
		c = mix(bc, COLOR.rgb, m * fadek);
		em = COLOR.rgb * m * fadek * (0.35 + 0.6 * night);
	} else if (k == 11) {
		c = mix(c, vec3(1.0, 1.0, 1.0), step(0.5, fract(uv.x / max(prm, 0.2) * 0.5)));
	} else if (k == 12) {
		// 树叶 / 绿篱：一簇一簇的深浅
		vec3 wp = wpos * (prm > 0.5 ? 0.55 : 0.30);
		float n = texture(noise_tex, wp.xy + wp.z * 0.37).r * 0.5 + texture(noise_tex, wp.zy * 1.7 + 0.3).r * 0.5;
		float fw = max(fwidth(n), 1e-4) * 0.8;
		c = mix(c, c * vec3(0.95, 0.89, 0.96), smoothstep(0.56 - fw, 0.56 + fw, n));
		c = mix(c, min(c * 1.05 + 0.02, vec3(1.0)), 1.0 - smoothstep(0.38 - fw, 0.38 + fw, n));
	} else if (k == 13) {
		// 瓦：一排排错开
		float row = uv.y / 0.55;
		float col = uv.x / 0.8 + 0.5 * mod(floor(row), 2.0);
		float fw = max(fwidth(row), fwidth(col));
		float fade = 1.0 - smoothstep(0.2, 0.6, fw);
		c *= 1.0 + (h21(vec2(floor(col), floor(row))) - 0.5) * 0.16 * fade;
		c = mix(c, c * 0.72, max(ln(row, 0.07), ln(col, 0.03) * 0.6) * fade);
		c = mix(c, c * 1.18, band(fract(row), 0.06, 0.16) * 0.5 * fade);
	} else if (k == 14) {
		// 白墙：横缝 + 错缝的竖线，很淡
		float row = uv.y / 1.1;
		float col = uv.x / 2.2 + 0.5 * mod(floor(row), 2.0);
		c = mix(c, c * vec3(0.86, 0.89, 0.96), max(ln(row, 0.018), ln(col, 0.010)) * 0.7);
	} else if (k == 15) {
		// 小屏幕：彩色底 + 跳动的条 + 圆环
		vec2 q = uv;
		float t = TIME * 0.5 + prm * 3.1;
		vec3 a = COLOR.rgb;
		vec3 b = mix(vec3(1.0), COLOR.gbr, 0.35);
		float m = step(0.5, fract((q.x + q.y) * 0.35 + t * 0.3));
		vec3 sc = mix(a, mix(a, b, 0.55), m);
		float bar = step(fract(q.y * 3.0), 0.55) * step(q.x, 0.4 + 1.6 * h21(vec2(floor(q.y * 3.0), floor(t * 1.5) + prm)));
		sc = mix(sc, vec3(1.0), bar * 0.55);
		em = sc * (0.85 + 0.35 * night);
		c = vec3(0.0);
	}
	ALBEDO = C(c);
	EMISSION = C(em);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
