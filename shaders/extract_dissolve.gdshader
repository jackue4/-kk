// 撤离演出的「场景消融」（scripts/extract_cine.gd，2026-12-14）。
// 用户给的参考视频：人一走，场景「由远及近」碎成一块块数字方块消失，锋面上是带像素格的彩虹碎块，消掉的地方是暗紫的虚空，
// 最后虚空里亮起一粒白点，再接结算页。
// 一张贴着主镜头的全屏面片（同 back_blur 的挂法），半透明里最后画（render_priority 最高）、不做深度测试：
//   · 读深度图算每个像素离镜头多远，比锋面 front 远的 → 画成虚空（不透明，把后面的场景和半透明特效一起盖掉）；
//   · 锋面附近的 → 方块状的彩虹像素格（随机一部分是黑缺口）；
//   · 其余 → discard，场景照常。
// 不读整屏画面（只读深度），手机 / 网页的兼容渲染器也能用；颜色按 sRGB 写，桌面档转线性。
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D dep : hint_depth_texture, filter_nearest;
uniform float front = 1000000.0;      // 消融锋面离镜头多远（米）：比它远的都消掉了
uniform float void_k = 0.0;           // 虚空里的紫灰云团显出来（0~1）
uniform float dot_k = 0.0;            // 白点（0~1）
uniform vec2 dot_uv = vec2(0.53, 0.6);
uniform float tm = 0.0;               // 演出时钟（秒）

vec3 lin(vec3 s) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return s;
#else
	return pow(max(s, vec3(0.0)), vec3(2.2));
#endif
}

// 整数哈希（不用 sin 哈希：手机 GPU 精度不够会出条纹）
float h21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536));
	uint h = q.x * 1664525u + q.y * 1013904223u;
	h ^= h >> 16u;
	h *= 2246822519u;
	h ^= h >> 13u;
	h *= 3266489917u;
	h ^= h >> 16u;
	return float(h & 16777215u) / 16777215.0;
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	// 只给主镜头用（面片挂在主镜头前 1 米；别的镜头 / 反射子视口看它都不是 1 米）
	if (abs(distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD) - 1.0) > 0.02) {
		discard;
	}
	vec2 px = SCREEN_UV * VIEWPORT_SIZE;
	float s = max(VIEWPORT_SIZE.y / 720.0, 0.5);
	float tq = floor(tm * 14.0);          // 碎块按 14 帧 / 秒跳

	// ---- 虚空：近黑底 + 慢慢飘的紫灰云团（视频里消完之后的那片底） ----
	vec2 cu = SCREEN_UV * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	float cl = vn(cu * 2.6 + vec2(tm * 0.06, 0.0)) * 0.65 + vn(cu * 5.2 - vec2(0.0, tm * 0.04)) * 0.35;
	float top = 1.0 - SCREEN_UV.y * 0.55;
	vec3 vs = mix(vec3(0.035, 0.03, 0.05), vec3(0.33, 0.27, 0.36) * top, void_k * smoothstep(0.32, 0.86, cl));
	// 白点：一粒小星，带一圈很淡的辉光、轻轻闪
	if (dot_k > 0.0) {
		vec2 dp = (SCREEN_UV - dot_uv) * VIEWPORT_SIZE / s;
		float r = length(dp);
		float tw = 0.8 + 0.2 * sin(tm * 17.0);
		vs += vec3(1.0) * dot_k * (smoothstep(2.6, 1.2, r) + 0.18 * tw * exp(-r * 0.22));
	}
	vec3 vcol = lin(vs);

	// ---- 这个像素离镜头多远 ----
	float d = texture(dep, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	bool sky = d >= 0.999999;
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
#else
	bool sky = d <= 0.0000001;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
#endif
	float dist = 600.0;                  // 天空按 600 米算：比远景略远，最先没
	if (!sky) {
		vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		dist = length(v.xyz / v.w);
	}

	// ---- 锋面：按「对数距离 + 方块噪声」比，消融的边是一块块横长的方块 ----
	vec2 b1 = floor(px / (vec2(84.0, 30.0) * s));
	vec2 b2 = floor(px / (vec2(22.0, 10.0) * s));
	float n = h21(b1 + vec2(17.0, 3.0)) * 0.6 + h21(b2 + vec2(91.0, 7.0)) * 0.4;
	float g = log(max(dist, 0.01)) + (n - 0.5) * 0.9 - log(max(front, 0.01));
	if (g > 0.0) {
		ALBEDO = vcol;
		ALPHA = 1.0;
	} else if (g > -0.45 && front < 100000.0) {
		float bk = 1.0 + g / 0.45;             // 贴着锋面 1，往里 0
		if (h21(b2 * 1.7 + vec2(tq, tq * 0.37)) > bk * 0.8) {
			discard;
		}
		// 像素格：4 像素一格，留 1 像素黑缝
		vec2 cell = mod(px, 4.0 * s);
		float grid = step(1.0 * s, cell.x) * step(1.0 * s, cell.y);
		float hue = fract(h21(b1 + vec2(tq)) * 0.7 + SCREEN_UV.x * 0.8 + SCREEN_UV.y * 0.3 + tm * 0.4);
		vec3 rb = 0.55 + 0.45 * cos(6.2831 * (hue + vec3(0.0, 0.33, 0.67)));
		rb = mix(rb, vec3(1.0), 0.3 + 0.45 * h21(b2 + vec2(7.0, tq)));
		vec3 c = mix(vs, rb, grid);
		if (h21(b1 * 3.1 + vec2(tq * 1.3, 5.0)) < 0.28) {
			c = vs;                          // 一部分直接是黑缺口
		}
		ALBEDO = lin(c);
		ALPHA = 1.0;
	} else {
		discard;
	}
}
