// TB-01 二阶「焚城」的天：龙对天喷出一道光柱，落点烧开一圈白炽的锋面，把原来的暮色天一路「烧掉」，露出后面翻滚的火云天幕。
// 一个套在镜头外面的大球壳（从里面看，跟着镜头走）。云是几层压在头顶的云盖：按世界坐标铺（镜头走动时几层之间有视差），
// 每层朝「天眼」（光柱打着的那一点）那边取一次差分当受光，云缝里透出后面的火光 —— 看着像有厚度的体积云，其实每层只查几次噪声。
// k = 烧开了多少（0 → 1，锋面从 hit_dir 往外扩）；out_k = 退场（三阶黑洞张开时从 out_dir 那边再烧掉，冷白的锋面）。
// 和黑洞同一路数：软边、有光晕，不走硬边赛璐璐（docs/05 5.7b）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float k = 0.0;
uniform float out_k = 0.0;
uniform vec3 hit_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 out_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_pos = vec3(0.0);
uniform float t = 0.0;
uniform float glow = 1.0;          // 天眼多亮（光柱还打着的时候更亮）
uniform float lite = 0.0;          // 1 = 手机 / 网页档：两层云、不算受光
uniform vec4 c_deep : source_color = vec4(0.11, 0.012, 0.04, 1.0);
uniform vec4 c_mid : source_color = vec4(0.50, 0.055, 0.07, 1.0);
uniform vec4 c_lit : source_color = vec4(1.0, 0.36, 0.08, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.84, 0.48, 1.0);
uniform vec4 c_cool : source_color = vec4(0.72, 0.86, 1.0, 1.0);

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
}

float sq_(float v) {
	return v * v;
}

float fbm(vec2 p) {
	// 贴图的 r / b 是两张不一样的柔和云噪声（g 是碎格子，不用）
	float a = textureLod(noise_tex, p, 0.0).r;
	float b = textureLod(noise_tex, p * 2.17 + vec2(0.37, 0.11), 0.0).b;
	float c = textureLod(noise_tex, p * 4.9 + vec2(0.71, 0.53), 0.0).r;
	return a * 0.58 + b * 0.29 + c * 0.13;
}

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// 云盖上的一点：h = 这层多高（米）。返回这层的贴图坐标（绕天眼拧成旋涡、慢慢转）和朝天眼的方向
void layer_uv(vec3 d, float h, float spin, out vec2 uv, out vec2 to_eye) {
	float dn = max(d.y, 0.0) + 0.10;                           // + 0.10：云盖往地平线弯下去，不会在天边拉成一条线
	vec2 p = d.xz * (h / dn) + cam_pos.xz;
	vec2 e = hit_dir.xz * (h / (max(hit_dir.y, 0.0) + 0.10)) + cam_pos.xz;
	vec2 rel = (p - e) / h;
	float r = length(rel);
	float tw = 0.8 / (0.7 + r) + spin;
	vec2 q = rot(rel, tw);
	uv = q * 0.30;
	to_eye = r > 1e-4 ? rot(-rel / r, tw) : vec2(0.0);
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec3 hd = normalize(hit_dir);
	float ang = acos(clamp(dot(d, hd), -1.0, 1.0));
	// ---- 火云天幕 ----
	vec3 col = vec3(0.0);
	float acc = 0.0;
	float near_eye = exp(-ang * 1.5);
	int layers = lite > 0.5 ? 2 : 3;
	for (int i = 0; i < layers; i++) {
		float fi = float(i);
		float h = 520.0 + 270.0 * fi;
		vec2 uv;
		vec2 te;
		layer_uv(d, h, t * (0.012 - 0.003 * fi) + fi * 1.7, uv, te);
		vec2 off = vec2(fi * 0.31, fi * 0.17);
		float den = fbm(uv + off);
		float th = 0.42 - 0.015 * fi;
		float cov = smoothstep(th, th + 0.07, den);
		// 受光：朝天眼那边薄 = 这一面被火照着（差分当法线用）
		float lit = 0.35;
		if (lite < 0.5) {
			float den2 = fbm(uv + te * 0.035 + off);
			lit = clamp((den - den2) * 9.0 + 0.28, 0.0, 1.0);
		}
		float thin = 1.0 - smoothstep(th + 0.01, th + 0.12, den);     // 云边薄的地方透火光
		vec3 body = mix(c_deep.rgb, c_mid.rgb, lit) * (0.80 + 0.22 * fi);
		body += c_lit.rgb * (thin * (0.22 + 0.40 * lit) + near_eye * lit * 0.40);
		col += (1.0 - acc) * cov * body;
		acc += (1.0 - acc) * cov;
	}
	// 云缝后面：烧着的天（离天眼越近越亮）
	vec3 bg = mix(c_mid.rgb * 1.1, c_lit.rgb, 0.30 + 0.70 * near_eye);
	col += (1.0 - acc) * bg;
	col += c_lit.rgb * smoothstep(0.28, 0.0, d.y) * 0.16;           // 天边被底下的火映红
	col = vec3(1.0) - exp(-col * 1.25);                             // 云本身不过曝（过曝的只留天眼和锋面：泛光只从它们出来）
	// 天眼：光柱打着的那一点，一团白炽 + 一圈软光晕
	float eye = exp(-sq_(ang / 0.10));
	col += c_hot.rgb * (eye * 1.5 + exp(-sq_(ang / 0.30)) * 0.30) * glow;
	// ---- 烧开的锋面（从天眼往外扩，边上起伏）----
	float nz = textureLod(noise_tex, d.xz / (abs(d.y) + 0.45) * 0.21 + vec2(t * 0.004, 0.0), 0.0).b * 1.6 - 0.25;
	float m = ang - (nz - 0.5) * 0.55;
	float front = k * 3.95 - 0.32;
	float inside = smoothstep(front, front - 0.05, m);
	float live = step(0.001, k) * (1.0 - smoothstep(0.9, 1.0, k));
	float rim = (exp(-sq_((m - front) / 0.035)) + 0.45 * exp(-sq_((m - front) / 0.13))) * live;
	col = mix(col, c_hot.rgb * 1.8, clamp(rim, 0.0, 1.0));
	float a = max(inside, clamp(rim, 0.0, 1.0));
	// ---- 退场：从 out_dir 那边被另一道冷白的锋面烧掉 ----
	float ang2 = acos(clamp(dot(d, normalize(out_dir)), -1.0, 1.0));
	float m2 = ang2 - (nz - 0.5) * 0.55;
	float front2 = out_k * 3.95 - 0.32;
	float gone = smoothstep(front2, front2 - 0.05, m2);
	float live2 = step(0.001, out_k) * (1.0 - smoothstep(0.9, 1.0, out_k));
	float rim2 = (exp(-sq_((m2 - front2) / 0.035)) + 0.45 * exp(-sq_((m2 - front2) / 0.13))) * live2;
	col = mix(col, c_cool.rgb * 1.6, clamp(rim2, 0.0, 1.0));
	a = max(a * (1.0 - gone), clamp(rim2, 0.0, 1.0) * a);
	a *= smoothstep(-0.03, 0.05, d.y);
	ALBEDO = col;
	ALPHA = a;
}
