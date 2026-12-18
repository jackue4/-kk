// 空间裂缝（开场、转阶段、二阶段大招、裂隙斩共用）。贴在一张长方形面片上，UV.x 沿裂缝。
// 里：有纵深的虚空（按视线方向采样，走动时里面的星云会错位）；断面：一片片晶面；边：白炽锯齿、红蓝错开；
// 外：往外卷的火丝 + 炸开的玻璃裂纹 + 一层压暗（亮天底下也看得清）。open 0 → 1 先撕长、再张开。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform float open = 0.0;
uniform float t = 0.0;
uniform float sd = 0.0;
uniform float asp = 2.4;           // 面片长宽比
uniform float wide = 0.30;         // 张开的半宽（占面片半高）
uniform float crack = 1.0;         // 外面的玻璃裂纹
uniform float surge = 0.0;         // 有东西要出来：里面亮起来
uniform vec3 c_ink : source_color = vec3(0.05, 0.02, 0.16);
uniform vec3 c_vio : source_color = vec3(0.45, 0.20, 1.0);
uniform vec3 c_mag : source_color = vec3(0.93, 0.30, 1.0);
uniform vec3 c_pink : source_color = vec3(1.0, 0.74, 0.95);
uniform vec3 c_cyan : source_color = vec3(0.42, 0.74, 1.0);

uniform float zk = 1.0;
varying vec3 v_w;
varying float v_s;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_s = length(MODEL_MATRIX[1].xyz);
	// 深度往镜头这边挪：裂缝（和正从里面出来的剑）切在整座城前面，不被楼挡住
	if (zk < 0.999) {
		vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		POSITION = PROJECTION_MATRIX * vp;
		vec4 q = PROJECTION_MATRIX * vec4(vp.xyz * zk, 1.0);
		POSITION.z = q.z / q.w * POSITION.w;
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

float h1(float n) { return fract(sin(n * 12.9898) * 4375.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453); }
float saw(float x) { float i = floor(x); return mix(h1(i), h1(i + 1.0), x - i) - 0.5; }
float jag(float x) { return saw(x * 3.1) + saw(x * 8.7 + 19.0) * 0.5 + saw(x * 24.0 + 61.0) * 0.22; }

float stars(vec2 q, float dens) {
	vec2 i = floor(q);
	vec2 f = fract(q) - 0.5;
	float h = h2(i);
	vec2 o = vec2(h2(i + 7.3), h2(i + 3.1)) * 0.7 - 0.35;
	float d = length(f - o);
	return step(1.0 - dens, h) * (smoothstep(0.08, 0.0, d) + 0.25 * smoothstep(0.26, 0.0, d)) * (0.6 + 0.4 * sin(t * (2.0 + h * 5.0) + h * 40.0));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;
	float ln = clamp(open * 2.6, 0.0, 1.0) * 0.86;                  // 先撕长
	float gape = smoothstep(0.22, 1.0, open);                      // 再张开
	float as_ = abs(p.x) / max(ln, 0.001);
	float e = max(1.0 - as_, 0.0);
	float body_e = pow(e, 0.62);
	float x = p.x * asp;
	float cl = (jag(x * 0.8 + sd) * 0.15 + saw(x * 0.55 + sd * 3.0) * 0.22) * min(e * 3.0, 1.0);
	float hw = (0.012 + wide * gape) * body_e * (0.82 + 0.36 * saw(x * 1.1 + sd * 7.0));
	float y = p.y - cl;
	float wt = hw * (1.0 + 0.55 * jag(x + 11.0 + sd));
	float wb = hw * (1.0 + 0.55 * jag(x * 1.07 + 43.0 + sd));
	float d = max(y - wt, -y - wb);
	d = max(d, (as_ - 1.0) * ln * asp * 0.6);                       // < 0 = 在裂口里
	vec3 hot = mix(c_pink, vec3(1.0), 0.55);
	vec3 col = vec3(0.0);
	float a = 0.0;
	float lim = (1.0 - smoothstep(0.72, 0.98, abs(p.y))) * (1.0 - smoothstep(0.88, 1.0, abs(p.x)));
	if (d > 0.0) {
		// 火丝：贴着断口往外舔，越远越细
		float fl = texture(nz_b, vec2(x * 0.42 + sd, d * 0.55 - t * 0.42)).g;
		float fs = texture(nz_a, vec2(x * 0.9 - sd, d * 1.1 - t * 0.7)).b;
		float reach = 0.30 * (0.25 + gape) * (0.4 + 0.6 * min(e * 2.5, 1.0));
		float lick = smoothstep(0.30, 0.75, fl * 0.75 + fs * 0.45 - d / max(reach, 0.01) * 0.42);
		col += mix(c_vio, c_mag, fl) * lick * 1.05;
		col += c_pink * pow(lick, 3.0) * 0.6;
		// 光晕
		float g = exp(-d * 9.0 / (0.35 + gape)) * min(e * 4.0, 1.0);
		col += c_vio * g * 0.9 + c_mag * exp(-d * 26.0) * 0.8 * min(e * 5.0, 1.0);
		// 玻璃裂纹：从断口炸出去的细线，离得近的亮
		float rr = length(vec2(p.x * 0.75 * asp * 0.5, p.y));
		float shard = texture(nz_b, vec2(x * 0.33 + sd * 0.7, p.y * 0.62)).b;
		float ck = smoothstep(0.50, 0.74, shard) * crack * (1.0 - smoothstep(0.25, 0.85, rr)) * smoothstep(0.02, 0.2, open) * exp(-d * 1.6);
		col += mix(c_cyan, c_pink, shard) * ck * 0.95;
		// 白炽的边，三色错开
		vec3 rim = vec3(exp(-abs(d - 0.010) * 70.0), exp(-d * 95.0), exp(-abs(d - 0.004) * 60.0));
		col += rim * hot * 1.5 * min(e * 8.0, 1.0);
		a = clamp(lick * 0.75 + g * 0.55 + ck * 0.5, 0.0, 0.92);
		col += c_ink * a * 0.5;
	} else {
		float in_d = -d;
		vec3 rd = normalize(v_w - CAMERA_POSITION_WORLD);
		vec3 ax = normalize(MODEL_MATRIX[0].xyz);
		vec3 ay = normalize(MODEL_MATRIX[1].xyz);
		vec3 az = normalize(MODEL_MATRIX[2].xyz);
		vec2 q = vec2(dot(rd, ax), dot(rd, ay)) / max(abs(dot(rd, az)), 0.12) + sd;
		// 往深处旋进去的星云
		vec2 c = p * vec2(asp, 1.0);
		float r = length(c) + 0.15;
		float an = atan(c.y, c.x) / 6.2831853;
		float n1 = texture(nz_a, q * 0.45 + vec2(t * 0.02, 0.0)).r;
		float n2 = texture(nz_b, vec2(an * 2.0 + 0.5 / r + t * 0.05, log(r) * 0.5 - t * 0.35)).r;
		col = c_ink * (0.3 + 0.8 * n1);
		col += mix(c_vio, c_mag, n1) * pow(smoothstep(0.38, 0.9, n2), 2.0) * 0.85;
		col += c_cyan * smoothstep(0.62, 0.95, n1 * n2 * 2.0) * 0.35;
		col += vec3(0.85, 0.9, 1.0) * stars(q * 16.0, 0.35) * 1.3 + mix(c_cyan, c_pink, n2) * stars(q * 8.0 + 5.0, 0.2);
		col += mix(c_mag, hot, 0.5) * surge * exp(-r * 3.4) * 1.1;
		// 断面晶片
		float tk = 0.075 * (0.4 + gape) * (1.0 + 0.9 * saw(x * 4.0 + 33.0));
		float iw = in_d / max(tk, 0.004);
		float fct = h2(vec2(floor(x * 4.0 + in_d * 9.0), step(0.0, y) + sd));
		vec3 wc = mix(mix(c_mag, c_pink, 0.6) * 1.2, c_vio * 0.35, smoothstep(0.0, 0.9, iw)) * (0.25 + 0.65 * fct);
		col = mix(wc, col, smoothstep(0.9, 1.0, iw));
		col += vec3(exp(-in_d * 60.0), exp(-in_d * 85.0), exp(-abs(in_d - 0.006) * 55.0)) * hot * 1.5;
		col += mix(c_vio, c_mag, 0.3) * exp(-in_d * 14.0) * 0.22;
		a = 1.0;
	}
	float k = lim * smoothstep(0.0, 0.04, open);
	ALBEDO = col * k;
	ALPHA = a * k;
}
