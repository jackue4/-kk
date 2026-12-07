// 雷神宙斯 · 镜头光斑层（不读屏、纯加色；2026-12-07，参考图 _tasks/inherit/leishen_zeus/ref/ref2.jpg）。
// 由 scripts/inherit/leishen_zeus/lz_post.gd 驱动，盖在读屏那张（lzp_post）上面：世界被压暗时光斑照样亮。
//   ① 变形宽银幕镜头的横向光斑：穿过最亮点、横贯屏幕的细长暖白横线（两条槽位）—— 芯很细、最亮点附近鼓起来、
//      往两头拖到屏幕边还剩一点、末端偏琥珀色；上面压一条更宽更淡的冷蓝鬼影线，对面（过屏幕中心的镜像点）一小团蓝色鬼影。
//   ② 棱镜漏光：四个角各一条斜着扫进来的彩虹光带（光谱横穿光带、沿着光带有细条纹和明暗团块，旁边一条更淡的反向回声带）。
// 全是指数 / 平滑阶跃，没有噪声、不采贴图。
shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec4 s0 = vec4(0.5, 0.5, 0.0, 0.0);    // 横线：xy = 位置（屏幕 uv）· z = 亮度 · w = 觉醒（0 暖白 / 1 淡金）
uniform vec4 s1 = vec4(0.5, 0.5, 0.0, 0.0);
uniform vec2 s_len = vec2(1.0, 1.0);           // 两条各自伸出去多长（0..1）
uniform vec4 pr_k = vec4(0.0);                 // 棱镜漏光四个角的亮度：左上 · 右上 · 左下 · 右下
uniform vec4 pr_p = vec4(0.0);                 // 各自扫进来多少（0..1+）
uniform vec4 pr_seed = vec4(0.0);

float ign(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// 0 红 → 橙 → 黄 → 绿 → 青 → 蓝 → 1 紫
vec3 spectrum(float t) {
	t = clamp(t, 0.0, 1.0);
	return clamp(vec3(
			smoothstep(0.56, 0.24, t) + 0.55 * smoothstep(0.8, 1.0, t),
			1.0 - abs(t - 0.4) * 2.7,
			smoothstep(0.42, 0.72, t)), 0.0, 1.0);
}

// p / c：x 已乘宽高比、y 朝下，屏高为 1
vec3 streak(vec2 p, vec2 c, float k, float len, float aw, float aspect) {
	float dy = p.y - c.y;
	if (abs(dy) > 0.11) {
		return vec3(0.0);
	}
	float ax = abs(p.x - c.x) / aspect;           // 离最亮点多远（屏宽为 1）
	float reach = ax / max(len, 0.04);
	// 沿线：近处很亮，拖到屏幕两头还剩一点；没伸满的时候末端收尖
	float along = 1.0 / (1.0 + reach * reach * 11.0) + 0.2 * smoothstep(1.3, 0.15, reach);
	along *= smoothstep(1.18, 0.82, reach);
	float hot = exp(-ax * ax * 330.0);
	// 线上细微的明暗（镜片上的拉丝），不动
	along *= 0.9 + 0.1 * sin(ax * 61.0 + c.x * 17.0) * sin(ax * 23.0 + 1.3);
	float w0 = 0.0018 * (1.0 + 2.4 * hot);
	float core = exp(-dy * dy / (w0 * w0));
	float halo = exp(-abs(dy) / (0.0095 * (1.0 + 1.8 * hot)));
	vec3 warm = mix(vec3(1.0, 0.93, 0.72), vec3(1.0, 0.86, 0.5), aw);
	vec3 tail = mix(vec3(1.0, 0.8, 0.42), vec3(1.0, 0.64, 0.22), aw);
	vec3 cc = mix(tail, warm, clamp(along * 1.5, 0.0, 1.0));
	vec3 o = cc * (core * along * 1.2 + halo * along * 0.28);
	// 最亮点：一颗压扁的白热光核
	vec2 hd = vec2((p.x - c.x) * 0.3, dy);
	o += mix(vec3(1.0, 0.98, 0.94), warm, 0.4) * exp(-dot(hd, hd) / 0.00022) * 0.75 * len;
	// 冷蓝鬼影线：更宽、更淡、压在暖线上沿
	float gy = dy - 0.0075;
	float galong = 1.0 / (1.0 + reach * reach * 4.5) * smoothstep(1.05, 0.5, reach);
	o += vec3(0.38, 0.56, 1.0) * exp(-gy * gy / 0.00003) * galong * 0.13;
	return o * k;
}

// 过屏幕中心镜像过去的一小团蓝色鬼影（p / c 同上，原点在屏幕中心）
vec3 ghost(vec2 p, vec2 c, float k) {
	vec2 g = -c * 0.62;
	vec2 d = (p - g) * vec2(0.55, 1.0);
	float r2 = dot(d, d);
	float ring = exp(-r2 / 0.0011) * 0.5 + smoothstep(0.0032, 0.0022, r2) * smoothstep(0.0012, 0.0022, r2) * 0.35;
	return vec3(0.35, 0.55, 1.0) * ring * 0.16 * k;
}

// 一个角的彩虹漏光。q：这个角在原点、往屏幕里为正（x 离竖边多远、y 离横边多远，屏高为 1）
vec3 leak(vec2 q, float k, float prog, float seed) {
	if (q.x > 0.95 || q.y > 0.62) {
		return vec3(0.0);
	}
	float tilt = 0.2 + 0.08 * sin(seed * 5.0);
	vec2 a = normalize(vec2(1.0, tilt));
	float u = dot(q, a);                          // 沿光带，离屏幕边多远
	float v = dot(q, vec2(-a.y, a.x));            // 横穿光带，朝屏幕里为正
	float wid = 0.2 + 0.035 * sin(seed * 2.3);
	float v0 = 0.165 + 0.045 * sin(seed * 3.1) - (1.0 - min(prog, 1.0)) * 0.3 + max(prog - 1.0, 0.0) * 0.05;
	float reach = 0.36 + 0.46 * min(prog, 1.0) + 0.06 * max(prog - 1.0, 0.0);
	// 光带中线带一点起伏（不是尺子画的）
	float wob = (sin(u * 8.0 + seed * 3.0) * 0.07 + sin(u * 21.0 - seed * 1.7) * 0.022) * wid;
	// 光带宽窄不匀（靠屏幕边那头宽，往里收）
	float wd = wid * (0.82 + 0.3 * smoothstep(0.5, 0.0, u) + 0.1 * sin(u * 6.0 + seed * 1.3));
	float t = (v - v0 + wob) / wd + 0.5;
	float across = smoothstep(-0.1, 0.42, t) * smoothstep(1.1, 0.58, t);
	float along = smoothstep(reach, reach * 0.05, u);
	along = along * along * (0.55 + 0.45 * along);
	// 细条纹（顺着光带，疏密不匀）+ 沿光带的明暗团块
	float str = 0.7 + 0.2 * sin(v * 96.0 + seed * 9.0 + sin(u * 7.0 + seed) * 1.6) + 0.1 * sin(v * 233.0 + u * 11.0);
	float blot = 0.66 + 0.34 * sin(u * 11.0 - seed * 4.0 + v * 7.0) * sin(u * 4.3 + seed * 2.0);
	// 颜色不是老老实实一条条排着：沿光带来回扭一点
	float tw = 0.16 * sin(u * 5.5 + seed * 2.1) + 0.07 * sin(u * 13.0 - seed);
	vec3 sc = spectrum(t * 1.02 + u * 0.42 - 0.07 + tw);
	sc = mix(sc, vec3(dot(sc, vec3(0.35))) + 0.12, 0.16);          // 抽掉一点饱和度（镜头里的漏光偏粉）
	float mid = across * across;
	vec3 o = (sc + vec3(0.22, 0.2, 0.16) * mid * mid) * across * along * str * blot;
	// 斜着压过来的另一束（更窄、光谱错开半截）：两束叠着的地方混出粉 / 青
	vec2 a2 = normalize(vec2(1.0, tilt + 0.34));
	float u2 = dot(q, a2);
	float t3 = (dot(q, vec2(-a2.y, a2.x)) - v0 * 0.72) / (wid * 0.55) + 0.5;
	float ac3 = smoothstep(-0.1, 0.45, t3) * smoothstep(1.1, 0.55, t3);
	float al3 = smoothstep(reach * 0.8, 0.0, u2);
	o += spectrum(fract(t3 * 0.9 + 0.45 + u2 * 0.3)) * ac3 * al3 * al3 * 0.42 * (0.75 + 0.25 * str);
	// 光带两侧漫出去的一层淡光（漏光是糊的）
	float soft = smoothstep(-0.7, 0.4, t) * smoothstep(1.7, 0.6, t);
	o += spectrum(t * 0.7 + 0.15 + u * 0.4) * soft * along * 0.2;
	// 回声：更靠里的一抹糊开的红 / 品红（光谱尾巴绕回来），不是第二条彩虹
	float t2 = (v - v0 - wid * 1.05) / (wid * 0.9) + 0.5;
	float ac2 = smoothstep(-0.1, 0.5, t2) * smoothstep(1.1, 0.5, t2);
	o += mix(vec3(1.0, 0.25, 0.2), vec3(0.75, 0.3, 0.9), clamp(t2, 0.0, 1.0)) * ac2 * smoothstep(reach * 0.75, 0.0, u) * 0.2 * blot;
	return o * k * 1.2;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
	vec3 col = vec3(0.0);
	if (s0.z > 0.001) {
		vec2 c = (s0.xy - 0.5) * vec2(aspect, 1.0);
		col += streak(p, c, s0.z, s_len.x, s0.w, aspect) + ghost(p, c, s0.z);
	}
	if (s1.z > 0.001) {
		vec2 c = (s1.xy - 0.5) * vec2(aspect, 1.0);
		col += streak(p, c, s1.z, s_len.y, s1.w, aspect) + ghost(p, c, s1.z);
	}
	float hx = aspect * 0.5;
	if (pr_k.x > 0.001) {
		col += leak(vec2(hx + p.x, 0.5 + p.y), pr_k.x, pr_p.x, pr_seed.x);
	}
	if (pr_k.y > 0.001) {
		col += leak(vec2(hx - p.x, 0.5 + p.y), pr_k.y, pr_p.y, pr_seed.y);
	}
	if (pr_k.z > 0.001) {
		col += leak(vec2(hx + p.x, 0.5 - p.y), pr_k.z, pr_p.z, pr_seed.z);
	}
	if (pr_k.w > 0.001) {
		col += leak(vec2(hx - p.x, 0.5 - p.y), pr_k.w, pr_p.w, pr_seed.w);
	}
	// 8 位加色的缓坡会出条带：抖半个色阶
	col += (ign(FRAGCOORD.xy) - 0.5) / 255.0 * step(0.002, max(col.r, max(col.g, col.b)));
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
