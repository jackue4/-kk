// SF-BOSS 三阶段「另一个空间」的天空盒（负责人 2026-12-15：「做一个天空盒过渡的表现，切换到另一个空间，只需要眼珠本体，要有近大远小」；后来眼改成火焰之眼，这里跟着换成暗酒红的底）。
// 两张网格共用：跟着相机走的大球（天）+ 贴着海面铺出去的圆盘（海也换成虚空）。都按视线方向上色，所以接缝看不出来。
// 从二阶段那道裂缝开始往外吃：front = 离裂缝多少度以内已经是另一个空间，边上一圈白炽的锯齿 + 紫粉光带。收回去就是倒着走。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform bool lite = false;
uniform bool floor_m = false;                 // 贴海面的那张
uniform float t = 0.0;
uniform float front = 0.0;                    // 度，0~190
uniform float rage = 0.0;
uniform vec3 ax_m = vec3(0.0, 0.0, -1.0);     // 裂缝正中朝哪（水平）
uniform vec3 ax_s = vec3(1.0, 0.0, 0.0);      // 沿裂缝
uniform vec3 hub = vec3(0.0, 0.48, -0.88);    // 涡心：最大那只眼的正后方，远处的东西都从那儿流过来
uniform vec3 c_ink : source_color = vec3(0.034, 0.008, 0.040);
uniform vec3 c_vio : source_color = vec3(0.30, 0.05, 0.36);
uniform vec3 c_mag : source_color = vec3(0.80, 0.06, 0.13);
uniform vec3 c_pink : source_color = vec3(1.0, 0.36, 0.14);
uniform vec3 c_cyan : source_color = vec3(0.42, 0.10, 0.50);
uniform vec3 c_red : source_color = vec3(0.95, 0.06, 0.10);

varying vec3 v_w;

void vertex() {
	vec3 w;
	if (floor_m) {
		float r = length(VERTEX.xz);
		// 托在桥底下不远，岸边的房子、滩涂全沉进去；越远越高，但总在镜头下面（掉下去的时候跟着镜头沉）
		float y0 = min(MODEL_MATRIX[3].y, CAMERA_POSITION_WORLD.y - 7.0);
		w = vec3(CAMERA_POSITION_WORLD.x + VERTEX.x, max(mix(y0, CAMERA_POSITION_WORLD.y - 7.0, smoothstep(130.0, 700.0, r) * 0.88), 1.2), CAMERA_POSITION_WORLD.z + VERTEX.z);
	} else {
		w = CAMERA_POSITION_WORLD + VERTEX;
	}
	v_w = w;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
}

float h1(float n) { return fract(sin(n * 12.9898) * 4375.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453); }
float saw(float x) { float i = floor(x); return mix(h1(i), h1(i + 1.0), x - i) - 0.5; }

float stars(vec2 q, float dens, float px) {
	vec2 i = floor(q);
	vec2 f = fract(q) - 0.5;
	float h = h2(i);
	vec2 o = vec2(h2(i + 7.3), h2(i + 3.1)) * 0.6 - 0.3;
	float d = length(f - o);
	float tw = 0.6 + 0.4 * sin(t * (0.8 + h * 2.5) + h * 40.0);
	return step(1.0 - dens, h) * (smoothstep(px, 0.0, d) + 0.22 * smoothstep(px * 3.4, 0.0, d)) * tw;
}

void fragment() {
	vec3 rd = normalize(v_w - CAMERA_POSITION_WORLD);
	// ---------- 吃到哪了 ----------
	float a = atan(dot(rd, ax_s), dot(rd, ax_m));
	float ac = clamp(a, -1.38, 1.38);
	float el = atan(tan(0.506) * cos(ac * 0.85)) + 0.00227 * ac * 57.3;
	vec3 hz = ax_m * cos(ac) + ax_s * sin(ac);
	vec3 pa = hz * cos(el) + vec3(0.0, sin(el), 0.0);
	float ang = degrees(acos(clamp(dot(rd, pa), -1.0, 1.0)));
	float u = a * 9.0 + rd.y * 5.0;
	float jag = saw(u) * 5.0 + saw(u * 2.7 + 13.0) * 2.6 + (lite ? 0.0 : saw(u * 8.1 + 41.0) * 1.1);
	float d = ang - front + jag * clamp(front * 0.05, 0.0, 1.6);        // < 0 = 已经在另一边
	vec3 hot = vec3(1.0, 0.90, 0.74);
	vec3 col;
	float al = 1.0;
	if (d > 0.0) {
		float w = 5.0 + front * 0.05;
		float body = exp(-d / w);
		if (body < 0.02 || front <= 0.01) {
			discard;
		}
		float silk = textureLod(nz_b, vec2(a * 0.9 + t * 0.05, d * 0.035 + rd.y * 0.3), 0.0).r;
		col = mix(c_vio * 0.6, c_mag, body) * body * (0.35 + 1.3 * smoothstep(0.3, 0.75, silk));
		col += hot * (exp(-d * 1.6) * 1.4) + c_pink * exp(-d * 0.55) * 0.5;
		al = clamp(body * 1.1, 0.0, 0.95);
		float on = smoothstep(0.0, 6.0, front) * smoothstep(188.0, 170.0, front);
		col *= on;
		al *= on;
	} else {
		// ---------- 另一个空间 ----------
		vec2 p = rd.xz / (1.0 + abs(rd.y));                             // 全天没有接缝的平面坐标
		p += vec2(0.9, -0.55) * rd.y * 0.42;                              // 斜着错开，脚下那半边不跟天上对称
		float down = smoothstep(0.05, -0.75, rd.y);
		// 涡：一切从 hub 那点往外流 —— 放射的丝越往外越宽，看得出是往里头深下去的
		vec3 hx = normalize(cross(hub, vec3(0.0, 1.0, 0.0)));
		vec3 hy = cross(hx, hub);
		float rad = acos(clamp(dot(rd, hub), -1.0, 1.0));
		float an = atan(dot(rd, hy), dot(rd, hx)) / 6.2831853;
		float lg = log(rad + 0.06);
		float thr = textureLod(nz_a, vec2(an * 7.0 + lg * 0.45, lg * 0.30 - t * 0.016), 0.0).r;
		// 大块的云：低频打底、弯一弯，边缘再咬碎一点；压得很暗，把眼珠让出来
		float n1 = textureLod(nz_a, p * 0.30 + vec2(t * 0.0012, 0.1), 0.0).r;
		float n2 = textureLod(nz_b, p * 0.42 + (n1 - 0.5) * 0.30 - vec2(0.0, t * 0.0016), 0.0).r;
		float n3 = textureLod(nz_a, p * 1.7 + n2 * 0.2, 0.0).r;
		float cl = n2 * 0.72 + n1 * 0.28 + (n3 - 0.5) * 0.16;
		float near_hub = exp(-rad * 1.5);
		float k1 = smoothstep(0.47, 0.62, cl);
		float k2 = smoothstep(0.62, 0.70, cl);
		col = c_ink * (0.45 + 0.5 * n1);
		col = mix(col, c_ink * 1.3 + c_vio * 0.10 + c_mag * 0.06 * near_hub, k1);
		col = mix(col, c_vio * 0.12 + c_mag * (0.05 + 0.20 * near_hub), k2 * 0.9);
		// 云边一线光，靠近涡心才亮
		col += mix(c_vio, c_pink, near_hub) * exp(-abs(cl - 0.635) * 70.0) * (0.05 + 0.42 * near_hub);
		// 从涡心甩出来的丝
		col += mix(c_vio, c_mag, 0.6) * pow(smoothstep(0.50, 0.85, thr), 1.6) * (0.04 + 0.95 * near_hub * smoothstep(0.1, 0.5, rad));
		// 涡心的光：压在最大那只眼背后，把它衬成剪影
		col += mix(c_mag, c_pink, 0.25) * exp(-rad * 3.2) * 0.60 + c_vio * exp(-rad * 1.35) * 0.20;
		// 天际线一抹青
		col += c_cyan * exp(-abs(rd.y + 0.02) * 9.0) * 0.13;
		float st = stars(p * 34.0, 0.13, 0.045) * 0.7 + stars(p * 15.0 + 4.0, 0.10, 0.030) * 1.2;
		if (!lite) {
			st += stars(p * 70.0 + 9.0, 0.16, 0.07) * 0.4;
		}
		col += mix(vec3(0.85, 0.82, 1.0), vec3(1.0, 0.72, 0.55), n2) * st * (1.0 - 0.75 * k2);
		// 远得只剩一点火光的眼：两头尖的一小簇火、中间一道黑缝，一闪一闪，数不清
		vec2 gq = p * 7.0;
		vec2 gi = floor(gq);
		float gh = h2(gi + 31.0);
		if (gh > 0.66) {
			vec2 o = gq - gi - 0.5 - (vec2(h2(gi + 2.0), h2(gi + 5.0)) - 0.5) * 0.5;
			vec2 ru = normalize(p + 1e-4);                               // 这里的「竖直」
			vec2 q = vec2(dot(o, vec2(-ru.y, ru.x)), dot(o, ru)) / mix(0.022, 0.050, h2(gi + 8.0));
			float bl = fract(t * 0.07 + gh * 9.0);
			float op = bl > 0.92 ? abs(bl - 0.96) / 0.04 : 1.0;
			float body = exp(-abs(q.x) * 1.1 - abs(q.y) / max(op, 0.1) * (1.6 + abs(q.x) * 1.4)) * smoothstep(5.0, 3.0, length(q));
			float slit = smoothstep(0.22, 0.10, abs(q.x) + 0.14 * q.y * q.y);
			col += (c_mag * body + c_pink * body * body * 1.5) * (1.0 - slit * 0.9 * step(abs(q.y), 1.0));
		}
		col = mix(col, col * vec3(0.45, 0.48, 0.70), down);              // 脚下更深
		col = mix(col, col * vec3(1.5, 0.40, 0.45) + c_red * 0.045, rage * 0.75);
		// 刚吃过去的那一圈还亮着
		col += (hot * exp(d * 1.3) * 1.2 + mix(c_vio, c_mag, 0.6) * exp(d * 0.16) * 0.55) * smoothstep(188.0, 165.0, front);
	}
	ALBEDO = col;
	ALPHA = al;
}
