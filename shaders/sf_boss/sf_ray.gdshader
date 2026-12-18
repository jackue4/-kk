// SF-BOSS「渊瞳」的激光（scripts/sf_boss/sf_fx.gd 的 ray()；照负责人给的参考图做）：
//   mode 0 芯：白炽的一根，被斜切的暗缝撕成一段段、一块块亮斑，往前冲；RGB 三色各错开一点（边上红 / 青的色差）；
//   mode 1 鞘：比芯粗一圈的流丝，蓝紫 + 品红，顶点按噪声往外甩成火舌尖刺；
//   mode 2 速度线：更外面一圈，细长的青 / 品红横线，一闪一闪地往前蹿；
//   mode 3 暗套：紧贴芯外面的一圈深色（参考图里亮芯外那层墨紫的缝），把芯衬出来。
// 开口圆筒（半径 1、高 0~1，UV.x 绕一圈、UV.y 沿炮身，分段多，顶点能甩出火舌）。zl = 炮长 ÷ 粗。k：0 一根线 → 1 全粗。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform int mode = 0;
uniform float k = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float zl = 20.0;
uniform float gain = 1.0;
uniform vec3 c_ice : source_color = vec3(0.72, 0.90, 1.0);
uniform vec3 c_vio : source_color = vec3(0.36, 0.30, 1.0);
uniform vec3 c_mag : source_color = vec3(1.0, 0.20, 0.78);
uniform vec3 c_ink : source_color = vec3(0.05, 0.02, 0.14);

varying float v_out;

float h1(float n) {
	return fract(sin(n * 127.1 + 3.7) * 43758.5453);
}

void vertex() {
	float z = UV.y * zl;
	v_out = 0.0;
	if (mode == 1) {
		// 鞘：出炮口先收着、往前张开；整条缓缓鼓动，几股长丝往外飘（低频，不出锯齿）
		float n = textureLod(nz_a, vec2(UV.x + seed, z * 0.012 - t * 0.9), 2.0).r;
		float o = pow(clamp(n * 1.5 - 0.45, 0.0, 1.0), 1.5);
		v_out = o;
		VERTEX.xz *= (0.75 + o * 0.9) * mix(0.15, 1.0, k) * mix(0.45, 1.0, smoothstep(0.0, 5.0, z));
	} else if (mode == 2) {
		VERTEX.xz *= 0.75 + 0.5 * h1(floor(UV.x * 36.0) + seed);
	} else {
		float w = textureLod(nz_a, vec2(UV.x + seed, z * 0.05 - t * 1.4), 0.0).r;
		VERTEX.xz *= 0.9 + 0.22 * w;
	}
}

// 亮斑：lat = 横着离中线多远（−1~1），z = 沿炮身（÷ 粗）；返回 0~1
float shred(float z, float lat) {
	float run = z - t * 16.0;
	// 斜切的缝：一条条，粗细疏密不一，有的宽到把光斑整个断开
	float p = run * 0.21 + lat * 0.34 + (texture(nz_a, vec2(run * 0.02, 0.3 + seed)).r - 0.5) * 0.8;
	float id = floor(p);
	float f = fract(p);
	float h = h1(id + seed);
	float wd = mix(0.06, 0.52, h * h);
	float cut = smoothstep(wd, wd + 0.07, f) * smoothstep(1.0, 0.97, f);
	// 顺着炮身拉长的丝：把光斑的上下边撕毛、从中间劈开
	float s1 = texture(nz_b, vec2(run * 0.018 + seed, lat * 0.30 + h * 0.6)).r;
	float s2 = texture(nz_b, vec2(run * 0.045 + seed * 2.0, lat * 0.62)).r;
	float st = s1 * 0.62 + s2 * 0.38;
	float w = mix(0.55, 0.95, h1(id * 3.1 + seed));
	float body = smoothstep(0.0, 0.16, w - abs(lat) + (st - 0.5) * 0.95);
	return body * cut;
}

void fragment() {
	vec3 ax = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 side = cross(VIEW, ax);
	float endon = 1.0 - smoothstep(0.12, 0.5, length(side));      // 顺着炮身看过去
	side = normalize(side + vec3(1e-4));
	vec3 nn = normalize(NORMAL);
	float lat = dot(nn, side);
	float z = UV.y * zl;
	float tip = smoothstep(0.0, 1.2, z) * smoothstep(0.0, 1.5, zl - z);
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (mode == 0) {
		float e = 0.13;
		float r = shred(z - e, lat * 1.02 + 0.04);
		float g = shred(z, lat);
		float b = shred(z + e, lat * 0.98 - 0.04);
		vec3 m = vec3(r, g, b);
		float any = max(r, max(g, b));
		float hot = 1.0 - smoothstep(0.0, 0.95, abs(lat));
		vec3 tint = mix(c_vio * 1.2, mix(c_ice, vec3(1.0), smoothstep(0.15, 0.5, hot)), smoothstep(0.0, 0.28, hot));
		col = m * tint * (1.0 + hot * 0.7);
		col = mix(col, vec3(1.0) * any * 1.25, endon * 0.7);
		a = any;
		// 光斑断开的地方不是空的：底下是蓝紫的流光，近中线偏品红
		float u = texture(nz_b, vec2(z * 0.03 - t * 1.3 + seed, lat * 0.25 + 0.2)).r;
		vec3 under = mix(c_vio * 0.75, c_mag * 0.9, smoothstep(0.5, 0.8, u)) * smoothstep(1.0, 0.35, abs(lat)) * (0.35 + 0.75 * u);
		col += under * (1.0 - any) * 0.85;
		a = max(a, smoothstep(1.0, 0.4, abs(lat)) * 0.55);
		a *= tip;
		col *= tip;
	} else if (mode == 1) {
		float run = z * 0.016 - t * 0.95;
		float n1 = texture(nz_b, vec2(run + seed, UV.x * 2.0)).r;
		float n2 = texture(nz_b, vec2(run * 1.9 + seed * 2.0, UV.x * 4.0 + 0.3)).r;
		float n3 = texture(nz_a, vec2(z * 0.02 - t * 0.8, UV.x * 2.0 + seed)).r;
		float n = n1 * 0.55 + n2 * 0.25 + n3 * 0.3;
		float th = mix(0.95, 0.50, k) + v_out * 0.06;
		float fil = smoothstep(th, th + 0.26, n);
		float core = smoothstep(th + 0.16, th + 0.30, n);
		float mg = smoothstep(0.42, 0.66, texture(nz_a, vec2(UV.x * 2.0 + seed * 1.7, z * 0.01 - t * 0.5)).r);
		vec3 cc = mix(c_vio, c_mag, mg);
		float sil = smoothstep(1.0, 0.75, abs(lat));
		col = (cc * fil * 0.9 + mix(cc, vec3(1.0), 0.55) * core * 0.55) * sil;
		a = fil * 0.34 * sil;
		col *= tip * mix(1.0, 0.4, endon);
		a *= tip * mix(1.0, 0.25, endon);
	} else if (mode == 2) {
		float id = floor(UV.x * 36.0);
		float f = abs(fract(UV.x * 36.0) - 0.5) * 2.0;
		float hh = h1(id * 1.7 + seed);
		float ph = fract(z / zl * (1.0 + hh) - t * (1.6 + hh * 2.2) + hh * 7.0);
		float dash = smoothstep(0.0, 0.05, ph) * (1.0 - smoothstep(0.08, 0.1 + 0.28 * hh, ph));
		float on = step(0.6, h1(id + floor(t * 9.0) * 0.37 + seed * 3.0));
		float ln = smoothstep(0.10, 0.02, f);
		vec3 cc = h1(id * 5.3) > 0.5 ? c_mag : vec3(0.30, 0.95, 1.0);
		col = mix(cc, vec3(1.0), 0.25) * ln * dash * on * k * (1.0 - endon);
		a = 0.0;
	} else {
		float f = 1.0 - abs(lat);
		float n = texture(nz_b, vec2(z * 0.09 - t * 2.0 + seed, UV.x * 3.0)).r;
		a = smoothstep(0.05, 0.4, f + (n - 0.5) * 0.5) * 0.62 * k * tip * (1.0 - endon);
		col = c_ink * a;
	}
	col *= gain;
	float mx = max(col.r, max(col.g, col.b));
	if (mx > 1.5) {
		col *= 1.5 / mx;
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
	// 贴到镜头跟前的那一截淡掉：光从镜头旁边扫过时不糊满整屏
	float nk = smoothstep(4.0, 13.0, length(VERTEX));
	ALBEDO *= nk;
	ALPHA *= nk;
}
