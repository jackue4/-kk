// SF-BOSS 三阶段的「火焰之眼」（照负责人 2026-12-15 给的参考图；原来写实的眼珠不要了，又闷又不好看）：
// 一圈烧着的火环、里头暗红的虹膜、一道竖着的黑瞳，左右各两股火舌往外拉、收成一个尖。全是火，没有实体。
// 眼是一张有朝向的平面（look = 它的正面），按视线和平面求交来画：左右看的时候整只眼真的转过去；虹膜比火环深一层，有视差。
// 真放在两百多米到一千多米不同的远处，所以近大远小；越远越暗、越融进底色。
// 三种用法：solo（大眼，look / rage 由脚本给）、MultiMesh 的一群小的、plane（脚底下那只：网格贴着虚空的「地」，眼在它下面朝上看）。
// INSTANCE_CUSTOM（MultiMesh）：r = 先后、g = 种子、b = 眨眼相位
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform bool lite = false;
uniform bool solo = false;
uniform bool plane = false;
uniform float t = 0.0;
uniform float come = 1.0;              // 0 → 1：从深处冲到跟前
uniform float open = 1.0;              // 0 = 一道横着的火线，1 = 整只睁开
uniform float sd = 0.0;
uniform vec3 eye_c = vec3(0.0);
uniform float eye_r = 100.0;           // 火环的半径；两翼伸到 2.7 倍
uniform vec3 look = vec3(0.0, 0.0, 1.0);
uniform vec3 side = vec3(1.0, 0.0, 0.0);      // 只有 plane 用：两翼朝哪
uniform vec3 look_w = vec3(0.0);       // 一群小的盯着哪
uniform vec3 hub = vec3(0.0);
uniform float stare = 0.0;
uniform float rage = 0.0;              // 蓄力：烧得更旺、两翼拉长
uniform float charge = 0.0;            // 瞳孔里亮起来
uniform float pupil = 0.2;
uniform float dimk = 0.0;              // 别的眼在蓄力：自己暗下去，让人一眼看到是哪只
uniform vec3 c_dark : source_color = vec3(0.10, 0.004, 0.012);
uniform vec3 c_red : source_color = vec3(0.80, 0.025, 0.02);
uniform vec3 c_org : source_color = vec3(1.0, 0.25, 0.03);
uniform vec3 c_gold : source_color = vec3(1.0, 0.74, 0.28);
uniform vec3 c_hot : source_color = vec3(1.0, 0.97, 0.82);

varying vec3 v_w;
varying flat vec3 v_o;
varying flat vec3 v_lk;
varying flat vec4 v_k;                  // 半径、种子、看得见多少、睁开多少

float h1(float n) { return fract(sin(n * 12.9898) * 4375.5453); }

void vertex() {
	vec3 o;
	float r;
	if (solo || plane) {
		o = eye_c;
		r = eye_r;
		v_lk = look;
		v_k = vec4(r, sd, smoothstep(0.02, plane ? 0.3 : 0.16, come), open);
	} else {
		vec4 c = INSTANCE_CUSTOM;
		o = MODEL_MATRIX[3].xyz;
		r = length(MODEL_MATRIX[0].xyz);
		float cm = clamp(come * 1.6 - c.r * 0.6, 0.0, 1.0);
		float e = 1.0 - pow(1.0 - cm, 3.0);
		o = hub + (o - hub) * mix(5.0, 1.0, e);
		o.y += sin(t * 0.35 + c.g * 40.0) * r * 0.22;
		// 各看各的：猛地甩一眼、停住；stare = 全看过来
		float st = t * 0.5 + c.g * 17.0;
		float si = floor(st);
		float sf = smoothstep(0.0, 0.16, fract(st));
		float lo = mix(h1(si + c.g * 91.0), h1(si + 1.0 + c.g * 91.0), sf) - 0.5;
		vec3 lk = normalize(look_w - o);
		vec3 sx = normalize(cross(lk, vec3(0.0, 1.0, 0.02)));
		v_lk = normalize(lk + sx * lo * 1.1 * (1.0 - stare));
		float bl = fract(t * 0.11 + c.b);
		v_k = vec4(r, c.g * 10.0, smoothstep(0.02, 0.4, cm), smoothstep(0.35, 1.0, cm) * (bl > 0.95 ? abs(bl - 0.975) / 0.025 : 1.0));
	}
	v_o = o;
	vec3 w;
	if (plane) {
		w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	} else {
		vec3 dr = o - CAMERA_POSITION_WORLD;
		float D = max(length(dr), r * 1.2);
		dr = normalize(dr);
		vec3 vr = normalize(cross(dr, vec3(0.0, 1.0, 0.001)));
		vec3 vu = cross(vr, dr);
		w = o + (vr * VERTEX.x * 3.5 + vu * VERTEX.y * 2.1) * r;
		// 天空盒只有 700 米：更远的眼把面片沿视线拉到它前面来画（眼还是按真的远近算）
		w = CAMERA_POSITION_WORLD + (w - CAMERA_POSITION_WORLD) * min(1.0, 600.0 / D);
	}
	v_w = w;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
}

// 温度 → 颜色：暗红 → 红 → 橙 → 金 → 白，每一档的边收得利落一点（漫画的火）
vec3 ramp(float h) {
	vec3 c = mix(vec3(0.0), c_dark, smoothstep(0.0, 0.16, h));
	c = mix(c, c_red, smoothstep(0.14, 0.40, h));
	c = mix(c, c_org, smoothstep(0.42, 0.60, h));
	c = mix(c, c_gold, smoothstep(0.66, 0.82, h));
	return mix(c, c_hot * 1.15, smoothstep(0.92, 1.15, h));
}

void fragment() {
	vec3 rd = normalize(v_w - CAMERA_POSITION_WORLD);
	vec3 oc = v_o - CAMERA_POSITION_WORLD;
	float R = v_k.x;
	vec3 nf = v_lk;
	vec3 ex = plane ? side : normalize(cross(vec3(0.0, 1.0, 0.0), nf));
	vec3 ey = plane ? cross(nf, ex) : cross(nf, ex);
	float dn = dot(rd, nf);
	if (v_k.z <= 0.0 || dn > -0.04) {
		discard;
	}
	vec3 hp = rd * (dot(oc, nf) / dn) - oc;
	vec2 p = vec2(dot(hp, ex), dot(hp, ey)) / R;
	vec3 hq = rd * (dot(oc - nf * R * 0.28, nf) / dn) - oc;              // 虹膜那一层：深一截
	vec2 q = vec2(dot(hq, ex), dot(hq, ey)) / R;
	float op = clamp(v_k.w, 0.0, 1.0);
	float sq = mix(0.04, 1.0, op);
	p.y /= sq;
	q.y /= sq;
	float s0 = v_k.y;
	float ax = abs(p.x);
	float sx = p.x < 0.0 ? 0.0 : 1.0;
	float r = length(p);
	if (ax > 3.4 || abs(p.y) > 2.2) {
		discard;
	}
	float an = atan(p.y, p.x) / 6.2831853;
	// ---------- 火的纹理：绕着环往外窜，两翼上往两头窜 ----------
	float w1 = textureLod(nz_a, p * 0.22 + vec2(s0, -t * 0.10), 0.0).r - 0.5;
	float fr = textureLod(nz_b, vec2(an * 3.0 + w1 * 0.6 + s0, r * 0.34 - t * 0.22), 0.0).r;
	float ff = textureLod(nz_a, vec2(an * 6.0 + w1 * 0.9 + r * 0.25 + s0 * 3.0, r * 0.42 - t * 0.36), 0.0).r;
	float fl = fr * 0.6 + ff * 0.5;                                       // 0.2~0.9
	// ---------- 火环 ----------
	float rr = r + w1 * 0.16 - (fl - 0.5) * 0.30;
	float ring = exp(-pow(abs(rr - 0.93) / (rr < 0.93 ? 0.10 : 0.17), 1.5));
	float tong = exp(-max(r - 0.95, 0.0) * 3.2) * smoothstep(0.36, 0.78, fl) * step(0.8, r);       // 往外舔的火舌
	float heat = ring * (0.62 + 0.75 * smoothstep(0.35, 0.75, ff)) + tong * 0.75;
	// ---------- 两翼：上下两股火，离环近的地方分开，越往外越靠拢，收成一个尖 ----------
	float wl = 2.65 + 0.40 * rage + 0.12 * sin(t * 1.3 + s0 + sx * 2.0);
	float u = clamp((ax - 0.75) / (wl - 0.75), 0.0, 1.0);
	float nw = textureLod(nz_b, vec2(ax * 0.20 - t * 0.22 + sx * 0.37 + s0, p.y * 0.62 + w1 * 0.25 + s0 * 2.0), 0.0).r;
	float nx = textureLod(nz_a, vec2(ax * 0.30 - t * 0.36 + sx * 0.21, p.y * 1.25 + w1 * 0.35 + s0), 0.0).r;
	float hy = 0.60 * pow(1.0 - u, 0.85) + (nw - 0.5) * 0.30 * (1.0 - u * 0.7);          // 这一股的中线
	float wd = mix(0.20, 0.055, u) * (0.55 + 0.9 * nx);
	float str = exp(-pow(abs(abs(p.y) - max(hy, 0.0)) / wd, 1.4));
	float gate = smoothstep(0.78, 1.05, ax) * smoothstep(wl, wl - 0.35, ax);
	str *= gate * (0.50 + 1.1 * smoothstep(0.34, 0.70, nx)) * mix(0.85, 1.25, smoothstep(0.55, 0.95, u));
	float web = gate * smoothstep(hy + 0.06, hy - 0.22, abs(p.y)) * (0.14 + 0.42 * smoothstep(0.45, 0.8, nw * 0.6 + nx * 0.5));       // 两股之间的余火
	heat = max(heat, str) + web * (1.0 - str) * 0.8;
	// 一身的余温
	float halo = exp(-length(p * vec2(0.62, 1.05)) * 1.35) * 0.42 + exp(-abs(p.y) * 3.0) * exp(-ax * 0.9) * 0.16;
	heat = heat * (0.86 + 0.30 * rage + 0.15 * charge) + halo * 0.55;
	vec3 col = ramp(heat);
	float al = clamp(heat * 1.15, 0.0, 0.92);
	// ---------- 虹膜 ----------
	float ri = length(q);
	float in_d = smoothstep(0.96, 0.80, r + w1 * 0.12);
	if (in_d > 0.0) {
		float ai = atan(q.y, q.x) / 6.2831853;
		float fb = textureLod(nz_b, vec2(ai * 9.0 + s0, ri * 0.30 - t * 0.05), 0.0).r;
		float fc = lite ? fb : textureLod(nz_a, vec2(ai * 19.0 + s0, ri * 0.40 - t * 0.09), 0.0).r;
		float ih = 0.20 + 0.40 * smoothstep(0.35, 0.80, fb * 0.6 + fc * 0.45) + 0.22 * smoothstep(0.45, 0.95, ri);
		// 竖瞳：黑缝，毛糙的金边
		float py = 0.80;
		float yy = min(abs(q.y) / py, 1.0);
		float ed = (textureLod(nz_a, vec2(q.y * 1.1 + s0, 0.3 + sx * 0.2 + t * 0.03), 0.0).r - 0.5) * 0.09;
		float pw = (pupil * 0.5 + 0.03) * (1.0 - pow(yy, 1.5));
		float pd = abs(q.x) - pw + ed * (1.0 - yy);
		ih += exp(-max(pd, 0.0) * 9.0) * (1.0 - yy * 0.8) * (0.50 + 0.45 * rage);
		vec3 ic = ramp(ih * (0.88 + 0.35 * rage));
		float aa = clamp(fwidth(q.x) * 1.5, 0.006, 0.2);
		float inp = smoothstep(aa, -aa, pd) * step(abs(q.y), py);
		vec3 hole = vec3(0.012, 0.0, 0.004) + c_hot * charge * exp(-abs(q.x) * 20.0) * 2.4;
		ic = mix(ic, hole, inp);
		col = mix(col, max(ic, col * 0.7 * (1.0 - inp)), in_d);
		al = mix(al, 0.96, in_d);
	}
	// 溅出来的火星
	if (!lite) {
		vec2 g = vec2(p.x * 7.0 - sign(p.x) * t * 0.9, p.y * 7.0 - t * 0.5) + s0 * 5.0;
		vec2 gi = floor(g);
		float gh = h1(gi.x * 7.13 + gi.y * 157.3);
		vec2 go = fract(g) - 0.5 - (vec2(h1(gh * 91.0), h1(gh * 53.0)) - 0.5) * 0.6;
		col += c_gold * step(0.90, gh) * smoothstep(0.10, 0.02, length(go)) * smoothstep(0.02, 0.12, halo) * smoothstep(0.75, 1.1, r) * 0.9;
	}
	// 蓄力：瞳孔里透出来的光
	col += c_hot * charge * (exp(-abs(q.x) * 9.0) * exp(-abs(q.y) * 1.6) * 0.9 + exp(-abs(p.y) * 26.0) * exp(-ax * 0.9) * 1.1);
	float edge = smoothstep(3.4, 2.7, ax) * smoothstep(2.2, 1.5, abs(p.y) * sq);
	// 远的暗下去；别的眼在蓄力时也让一让
	float far = smoothstep(280.0, 1700.0, length(oc));
	float k = (1.0 - 0.52 * far) * (1.0 - 0.45 * dimk * (1.0 - rage)) * edge * v_k.z;
	ALBEDO = col * k;
	ALPHA = al * edge * v_k.z;
}
