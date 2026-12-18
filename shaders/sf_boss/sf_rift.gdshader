// SF-BOSS 天裂 + 恶魔之眼（大招「万目」，照负责人 2026-12-15 给的第二张参考图）。一张网格画完：
// 外：沿裂缝流的紫粉光带 + 细等高线 + 白炽的锯齿边（红蓝错开一点）；里：有纵深的晶渊星空；深处一颗真的球 —— 视线和球求交，眼珠会转，裂缝就是它的眼眶。
// UV → 裂缝坐标（度）：s 沿裂缝 −84~84，v 横着 −34~34。天上是球面网格、海面是平面网格（se_rift.gd），着色器不分。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform bool lite = false;
uniform float t = 0.0;
uniform float tear = 1.0;          // 0 → 1：从中间往两头撕多远
uniform float open = 1.0;          // 裂口张多大
uniform float half_l = 80.0;       // 半长（度）
uniform float sd = 0.0;            // 种子：每道断口不一样
uniform float fade = 1.0;          // 化进异空间（三阶段）：1 → 0
uniform float eye_s = 0.0;         // 眼睛在裂缝的哪（度），那一段会鼓开
uniform float bulge = 1.0;         // 鼓多大（滑动时收一点 = 眯眼）
uniform float lid = 1.0;           // 眼睑 0 闭 1 睁
uniform float rage = 0.0;
uniform float power = 1.0;
uniform float charge = 0.0;        // 瞳孔里聚光
uniform float pupil = 0.2;
uniform vec3 eye_c = vec3(0.0, 0.0, -800.0);
uniform float eye_r = 210.0;
uniform vec3 look = vec3(0.0, 0.0, 1.0);
uniform vec3 ax_m = vec3(0.0, 0.0, -1.0);      // 往裂缝里去
uniform vec3 ax_s = vec3(1.0, 0.0, 0.0);
uniform vec3 ax_u = vec3(0.0, 1.0, 0.0);
uniform vec3 c_ink : source_color = vec3(0.045, 0.022, 0.14);
uniform vec3 c_vio : source_color = vec3(0.42, 0.22, 1.0);
uniform vec3 c_mag : source_color = vec3(0.90, 0.30, 1.0);
uniform vec3 c_pink : source_color = vec3(1.0, 0.62, 0.86);
uniform vec3 c_cyan : source_color = vec3(0.36, 0.74, 1.0);
uniform vec3 c_red : source_color = vec3(1.0, 0.07, 0.16);
uniform vec3 c_gold : source_color = vec3(1.0, 0.66, 0.20);

varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float h1(float n) { return fract(sin(n * 12.9898) * 4375.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453); }
float saw(float x) { float i = floor(x); return mix(h1(i), h1(i + 1.0), x - i) - 0.5; }

float jag(float x) {
	float r = saw(x * 0.16) + saw(x * 0.52 + 19.0) * 0.55;
	return lite ? r : r + saw(x * 1.7 + 61.0) * 0.24;
}

// 一层星：格子里一颗，大小亮度都不齐
float stars(vec2 q, float dens) {
	vec2 i = floor(q);
	vec2 f = fract(q) - 0.5;
	float h = h2(i);
	vec2 o = vec2(h2(i + 7.3), h2(i + 3.1)) * 0.7 - 0.35;
	float d = length(f - o);
	float tw = 0.65 + 0.35 * sin(t * (1.0 + h * 3.0) + h * 40.0);
	return step(1.0 - dens, h) * (smoothstep(0.07, 0.0, d) + 0.25 * smoothstep(0.24, 0.0, d)) * tw;
}

void fragment() {
	float s = (UV.x - 0.5) * 168.0;
	float v = (0.5 - UV.y) * 68.0;
	float ln = max(tear, 0.001) * half_l;
	float sn = s * 80.0 / half_l;
	float as = abs(s) / ln;
	float e = max(1.0 - as * as, 0.0);
	float bump = exp(-pow((s - eye_s) / 22.0, 2.0)) * bulge;
	// 一头宽一头细：往远处收成一根线
	float wid = e * mix(8.6, 1.5, smoothstep(-66.0, 60.0, sn)) + 12.5 * bump * smoothstep(0.0, 0.25, e);
	float hw = 0.30 * smoothstep(0.0, 0.2, e) + open * wid;
	float cl = jag(s * 0.45 + 70.0 + sd) * 1.8 * min(e * 3.0, 1.0) * (1.0 - 0.7 * bump);
	float ja = jag(s + 11.0 + sd);
	float jb = jag(s * 1.07 + 143.0 + sd);
	float wt = hw * (1.0 + 0.24 * ja) + ja * 0.8 * e * open;
	float wb = hw * (1.0 + 0.24 * jb) + jb * 0.8 * e * open;
	float y = v - cl;
	float d = max(y - wt, -y - wb);
	d = max(d, (as - 1.0) * ln * 0.35);
	float up = step(0.0, y);
	// 光带按不带锯齿的裂口算：丝是顺滑的，只有断口是碎的
	float ds = max(max(abs(v) - hw, (as - 1.0) * ln * 0.35), 0.0);

	vec3 hot = mix(c_pink, vec3(1.0, 0.95, 1.0), 0.45);
	vec3 col = vec3(0.0);
	float a = 0.0;
	float act = clamp(open * 1.2 + 0.25, 0.0, 1.0) * power;

	if (d > 0.0) {
		// ---------- 外面：光带。上沿厚、下沿薄一点，顺着裂缝一丝一丝地流 ----------
		float bt = mix(4.6, 8.6, up) * (0.25 + 0.75 * open) * (0.35 + 0.65 * min(e * 2.0, 1.0)) * mix(1.15, 0.45, smoothstep(-50.0, 70.0, sn));
		float far = exp(-ds / (bt * 1.9));
		if (far < 0.012) {
			discard;
		}
		float fa = texture(nz_a, vec2(s * 0.010 - t * 0.012, ds * 0.085 / max(bt * 0.2, 0.3) + s * 0.0016)).r;
		float fb = texture(nz_b, vec2(s * 0.0065 + t * 0.02, ds * 0.21 - s * 0.003)).r;
		float body = exp(-ds / bt);
		float silk = 0.30 + 1.15 * smoothstep(0.30, 0.72, fb) * (0.5 + fa);
		vec3 bc = mix(c_vio * 0.55, mix(c_vio, c_mag, 0.65), body);
		bc = mix(bc, c_pink, exp(-d / (0.22 * bt)) * 0.8);
		col = bc * body * silk * 1.6;
		// 一圈圈很细的等高线
		float cn = 0.5 + 0.5 * sin((ds + sin(s * 0.11 + t * 0.3) * 0.5) * 11.0 - t * 1.5);
		col += mix(c_vio, c_pink, body) * pow(cn, 6.0) * body * 0.22 * smoothstep(0.35, 0.65, fa);
		// 白炽的边：三个颜色各错开一点
		vec3 rim = vec3(exp(-abs(d - 0.12) * 3.4), exp(-d * 4.2), exp(-d * 2.6));
		col += rim * hot * (1.15 + 0.5 * fa);
		a = clamp(far * 0.92, 0.0, 0.94) * act;
		col += c_ink * 0.6 * a;
		col *= act;
	} else {
		// ---------- 里面 ----------
		float in_d = -d;
		vec3 rd = normalize(v_w - CAMERA_POSITION_WORLD);
		vec2 q = vec2(atan(dot(rd, ax_s), max(dot(rd, ax_m), 0.05)), dot(rd, ax_u));
		float n1 = texture(nz_a, q * 0.55 + vec2(t * 0.004, 0.0)).r;
		float n2 = texture(nz_b, q * vec2(0.9, 1.5) + 0.06 * sin(q.yx * 7.0 + t * 0.1) - vec2(t * 0.007, 0.0)).r;
		col = c_ink * (0.40 + 0.9 * n1);
		col += mix(c_vio * 0.35, c_mag * 0.55, n1) * pow(smoothstep(0.42, 0.95, n2), 2.0) * 0.55;
		col += vec3(0.80, 0.88, 1.0) * stars(q * 34.0, 0.34) * 1.3;
		if (!lite) {
			col += mix(c_cyan, c_pink, n2) * stars(q * 15.0 + 5.0, 0.22) * 1.2;
		}

		// 眼珠：视线离球心多近
		vec3 oc = CAMERA_POSITION_WORLD - eye_c;
		float b = dot(oc, rd);
		vec3 cv = (oc - rd * b) / eye_r;                          // 球心 → 视线最近点
		float rho = length(cv);
		vec3 vr = normalize(cross(rd, ax_u));
		vec3 vu = cross(vr, rd);
		vec2 pe = vec2(dot(cv, vr), dot(cv, vu));                  // 正对着看的圆盘坐标（−1~1）
		vec2 pc = vec2(dot(look, vr), dot(look, vu));              // 瞳孔在圆盘上的位置
		vec2 pp = pe - pc * 0.92;
		float pr = length(pp);
		float pan = atan(pp.y, pp.x) / 6.2831853;
		vec3 fire = mix(mix(c_mag, c_pink, 0.45), mix(c_red, c_gold, 0.35), rage);
		float show = smoothstep(0.0, 0.1, lid);
		float shade = 1.0;                                        // 光针被竖瞳 / 眼睑挡掉多少
		// 眼后一团光、一圈错开的青环
		col += mix(c_vio, c_red, rage * 0.7) * exp(-max(rho - 1.0, 0.0) * 4.2) * 0.75 * show;
		float ra = texture(nz_a, vec2(atan(pe.y, pe.x) * 0.3183, t * 0.02)).r;
		col += mix(c_cyan, c_pink, rage * 0.6) * smoothstep(0.018, 0.0, abs(rho - 1.13)) * smoothstep(0.42, 0.62, ra) * 0.9 * show;
		if (rho < 1.0) {
			float hz = sqrt(1.0 - rho * rho);
			vec3 nn = cv - rd * hz;                                 // 球面法线
			vec3 ex = normalize(cross(ax_u, look));
			vec3 ey = cross(look, ex);
			vec2 lp = vec2(dot(nn, ex), dot(nn, ey));
			float lz = dot(nn, look);
			float r = length(lp);
			float an = atan(lp.y, lp.x) / 6.2831853;
			// 眼白：墨紫，布满往瞳孔爬的血丝
			float wv = texture(nz_a, lp * 0.8 + 0.3).r;
			float ve = 1.0 - abs(2.0 * texture(nz_b, vec2(an * 4.0 + 0.10 * sin(r * 13.0 + an * 25.0) + 0.05 * sin(r * 31.0), r * 0.5 - t * 0.008)).r - 1.0);
			ve = pow(clamp(ve, 0.0, 1.0), 7.0);
			vec3 ec = c_ink * (0.55 + 0.8 * wv) + c_vio * 0.10;
			ec += mix(c_mag, c_red, 0.35 + 0.65 * rage) * ve * (0.9 + 0.9 * rage) * smoothstep(1.05, 0.5, r);
			// 虹膜：从瞳孔炸出来的针芒；越往外越暗，最外一圈青（怒了是血红）
			const float IR = 0.60;
			float ir = smoothstep(IR, IR - 0.02, r) * step(0.0, lz);
			float fi = texture(nz_b, vec2(an * 9.0, r * 0.25 - t * 0.03)).r;
			float fj = texture(nz_a, vec2(an * 23.0 + 0.4, r * 0.18 + t * 0.02)).r;
			float ray = smoothstep(0.30, 0.85, fi * 0.65 + fj * 0.5 + (0.25 - r) * 0.8);
			vec3 ic = mix(c_vio * 0.10, c_red * 0.12, rage) + fire * ray * mix(0.25, 1.5, smoothstep(IR, 0.08, r));
			ic += mix(hot, vec3(1.0, 0.90, 0.62), rage) * pow(ray, 3.0) * smoothstep(0.40, 0.05, r) * 1.5;
			ic += mix(c_cyan, c_red, rage) * (exp(-abs(r - IR + 0.035) * 44.0) * 1.5 + exp(-abs(r - IR * 0.66) * 60.0) * 0.35 * smoothstep(0.4, 0.6, fi));
			// 竖瞳：黑缝，白炽的镶边；蓄力时缝里亮起来
			float py = 0.47;
			float pw = pupil * (1.0 - pow(abs(lp.y) / py, 1.6));
			float pd = abs(lp.x) - max(pw, 0.0) * 0.5;
			float inp = smoothstep(0.012, -0.004, pd) * step(abs(lp.y), py);
			float edge = exp(-max(pd, 0.0) * 34.0) * smoothstep(py * 1.12, py * 0.7, abs(lp.y));
			ic += mix(hot, vec3(1.0, 0.82, 0.5), rage) * edge * 1.5;
			ic = mix(ic, vec3(0.006, 0.0, 0.018) + vec3(1.0, 0.94, 1.0) * charge * exp(-abs(lp.x) * 26.0) * 2.4, inp);
			ec = mix(ec, ic, ir);
			shade = mix(1.0, clamp(charge * 1.5, 0.03, 1.0), inp * ir);
			// 球的明暗：边上压暗，再一圈冷光（参考图里泡泡的青边）
			ec *= 0.28 + 0.72 * smoothstep(0.0, 0.62, hz);
			ec += mix(c_cyan, mix(c_mag, c_red, 0.6), rage * 0.75) * pow(1.0 - hz, 3.2) * 1.5;
			// 一点湿润的反光
			ec += vec3(0.85, 0.92, 1.0) * smoothstep(0.075, 0.02, length((pe - vec2(-0.30, 0.34)) * mat2(vec2(0.82, -0.57), vec2(0.4, 1.4)))) * 0.75;

			// 眼睑：上睑压得低、平，是盯着你的样子；下睑弧
			float lx = pe.x;
			float yu = mix(-0.20, 0.60 - 0.34 * lx * lx + 0.05 * jag(lx * 24.0), lid);
			float yl = mix(0.20, 0.60 - 0.50 * lx * lx + 0.05 * jag(lx * 21.0 + 40.0), lid);
			float ld = max(pe.y - yu, -pe.y - yl);                     // > 0 = 在睑上
			ec *= mix(0.30, 1.0, smoothstep(0.0, 0.30, yu - pe.y));        // 上睑的影子落在眼珠上
			float fc = h2(floor(vec2(lx * 6.0 + pe.y * 3.0, pe.y * 6.0 - lx * 2.0)));
			float sc = abs(fract(ld * 5.5 + abs(lx) * 1.6 + fc * 0.25) - 0.5) * 2.0;        // 一道道鳞脊
			vec3 lc = c_ink * (0.18 + 0.55 * fc) + mix(c_vio, c_mag, 0.25) * 0.30 * pow(sc, 5.0) * hz;
			lc += mix(c_vio, c_mag, fc) * exp(-ld * 11.0) * 0.5;
			lc += mix(c_cyan, c_mag, 0.4 + 0.4 * rage) * pow(1.0 - hz, 3.0) * 0.8;
			ec = mix(ec, lc, smoothstep(-0.004, 0.006, ld));
			shade = mix(shade, 0.22 + 0.4 * charge, smoothstep(-0.01, 0.03, ld));
			ec += mix(hot, mix(c_red, c_pink, 0.4), rage) * exp(-abs(ld) * 70.0) * 1.3 * smoothstep(0.98, 0.7, abs(lx));
			col = mix(col, ec, smoothstep(1.0, 0.988, rho) * show);
		}
		// 瞳孔炸出来的光针 + 顺着裂缝的一道长光
		float nd = texture(nz_a, vec2(pan * 5.0, 0.31 + t * 0.01)).r * texture(nz_b, vec2(pan * 13.0, 0.7 - t * 0.013)).r;
		float ne = smoothstep(0.20, 0.52, nd) * exp(-pr * mix(3.6, 2.0, charge));
		float st = exp(-abs(pp.y) * 46.0) * exp(-abs(pp.x) * 1.5) + exp(-abs(pp.x) * 60.0) * exp(-abs(pp.y) * 2.6) * 0.8;
		vec3 fl = mix(mix(c_pink, vec3(1.0), 0.35), mix(c_red, c_gold, 0.55), rage);
		col += fl * shade * (ne * (0.55 + 1.6 * charge) + st * (0.45 + 1.3 * charge) + exp(-pr * 7.0) * (0.18 + 1.4 * charge)) * show * smoothstep(0.3, 0.9, lid);

		// 断面：裂口的厚度，一片片晶面，越靠边越亮
		float tk = mix(0.8, 1.9, up) * (0.4 + 0.6 * min(hw * 0.2, 1.0));
		float iw = in_d / max(tk * (1.0 + 0.8 * saw(s * 0.9 + 33.0)), 0.05);
		float fct = h2(vec2(floor(s * 0.9 + in_d * 0.5), up + 3.0));
		vec3 wc = mix(mix(c_mag, c_pink, 0.6) * 1.15, c_vio * 0.34, smoothstep(0.0, 0.9, iw)) * (0.45 + 0.85 * fct);
		col = mix(wc, col, smoothstep(0.92, 1.0, iw));
		col += mix(c_vio, c_pink, 0.5) * exp(-abs(iw - 1.0) * 14.0) * 0.5;
		col += vec3(exp(-in_d * 4.5), exp(-in_d * 6.0), exp(-abs(in_d - 0.12) * 4.0)) * hot * 1.3;
		col += mix(c_vio, c_mag, 0.4) * exp(-in_d * 0.45) * 0.30;
		col *= act;
		a = 1.0;
	}
	float tip = smoothstep(half_l + 3.0, half_l - 14.0, abs(s));          // 网格两头收干净
	ALBEDO = col * tip * fade;
	ALPHA = a * tip * fade;
}
