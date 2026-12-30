// 飞弹的弹头（2026-12-22 照负责人新给的图，替掉原来的晶刃 sg_dart）：一颗能量球 ——
// 球心深蓝发暗、里头爬着亮丝，外面一圈亮青白的壳，前面顶着一道弓形激波，外头一层薄光晕。和 sg_comet 同一套弧线参数。
// 正对镜头的四边形（VERTEX.xy = -1..1），横轴对着飞的方向在画面上的投影；迎面飞来时激波收掉，就是一颗正圆的球。
shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform float now = 0.0;
const float EXT = 2.6;            // 四边形半边长是球半径的几倍
varying vec3 tint;
varying float gold;
varying float rnd;
varying float side_k;             // 横着飞 1，迎面 0
varying float app;
varying vec2 pp;
vec3 bez(vec3 a, vec3 b, vec3 c, float u) { return mix(mix(a, b, u), mix(b, c, u), u); }

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 p0 = o + MODEL_MATRIX[0].xyz;
	vec3 p1 = o + MODEL_MATRIX[1].xyz;
	vec3 p2 = o + MODEL_MATRIX[2].xyz;
	float s = (now - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	app = clamp((now - INSTANCE_CUSTOM.x + 0.55) / 0.35, 0.0, 1.0);      // 起飞前先在原地凝出来
	float u = clamp(s, 0.0, 1.0);
	vec3 d = normalize(bez(p0, p1, p2, min(u + 0.02, 1.0)) - bez(p0, p1, p2, max(u - 0.02, 0.0)));
	vec3 c = bez(p0, p1, p2, u);
	c -= d * smoothstep(-0.14, -0.02, s) * step(s, 0.0) * 0.8;            // 出手前往后一缩
	gold = step(1.0, INSTANCE_CUSTOM.w);
	float R = (0.20 + 0.55 * INSTANCE_CUSTOM.z) * mix(1.0, 0.85, gold) * app * (1.0 + 0.06 * sin(now * 31.0 + COLOR.a * 40.0));
	vec3 f = normalize(CAMERA_POSITION_WORLD - c);
	vec3 ax = d - f * dot(d, f);
	side_k = length(ax);
	vec3 alt = cross(vec3(0.0, 1.0, 0.0), f);
	ax = normalize(side_k > 0.02 ? ax : alt + vec3(1e-4, 0.0, 0.0));
	vec3 ay = cross(f, ax);
	c += (ax * VERTEX.x + ay * VERTEX.y) * R * EXT;
	if (s > 1.0 || app <= 0.0) { c = vec3(0.0, -9999.0, 0.0); }
	tint = COLOR.rgb;
	rnd = COLOR.a;
	pp = VERTEX.xy * EXT;
	VERTEX = (VIEW_MATRIX * vec4(c, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec3 c_core = mix(vec3(0.90, 0.98, 1.0), vec3(1.0, 0.97, 0.86), gold);
	vec3 c_hot = mix(mix(tint, vec3(0.36, 0.80, 1.0), 0.60), vec3(1.0, 0.82, 0.34), gold);
	vec3 c_deep = mix(tint * vec3(0.10, 0.12, 0.34) + vec3(0.0, 0.01, 0.07), vec3(0.42, 0.13, 0.01), gold);
	float r = length(pp);
	float fw = fwidth(r) + 0.015;
	float in_ = 1.0 - smoothstep(1.0 - fw, 1.0 + fw, r);
	// 球身：按球面取纹路，滚着往后走
	float z = sqrt(max(1.0 - r * r, 0.0));
	vec2 sp = pp / (1.0 + z) * 0.42 + vec2(now * 0.55 + rnd * 7.0, rnd * 3.0);
	float v = texture(nz_a, sp).b;
	float v2 = texture(nz_a, sp * 1.9 + vec2(now * 0.3, 0.4)).b;
	float fres = pow(clamp(r, 0.0, 1.0), 3.5);
	vec3 ball = mix(c_deep, tint * 0.75, fres * 0.8);
	ball += c_hot * (v * v * 1.0 + v2 * v2 * 0.5);
	ball += c_core * (smoothstep(0.80, 0.98, r) * 0.75 + exp(-dot(pp - vec2(0.30, 0.38), pp - vec2(0.30, 0.38)) * 16.0) * 0.55);
	// 外壳到光晕
	float shell = exp(-pow((r - 1.02) * 8.0, 2.0));
	float halo = exp(-max(r - 1.0, 0.0) * 2.6) * (1.0 - in_) * smoothstep(EXT, EXT * 0.55, r);
	// 弓形激波：前面一弯，两翼往后拖、越拖越淡
	vec2 q = pp + vec2(0.55, 0.0);
	float rr = length(q * vec2(1.0, 0.86));
	float an = q.x / max(length(q), 1e-3);
	float bow = exp(-pow((rr - 1.98) * mix(6.0, 11.0, smoothstep(0.2, 1.0, an)), 2.0)) * smoothstep(0.05, 0.85, an);
	float veil = smoothstep(1.0, 1.95, rr) * (1.0 - smoothstep(1.95, 2.02, rr)) * smoothstep(0.35, 1.0, an) * 0.30;
	float bk = smoothstep(0.15, 0.7, side_k);
	vec3 c = ball * in_;
	c += mix(c_hot, c_core, 0.55) * shell * 0.75;
	c += tint * halo * 0.50;
	c += (mix(c_hot, c_core, 0.5) * bow * 0.95 + tint * veil) * bk * (1.0 - in_);
	float a = clamp(in_ * 0.94 + shell * 0.5 + halo * 0.22 + bow * bk * 0.45, 0.0, 1.0);
	ALBEDO = c * app;
	ALPHA = a * app;
}
