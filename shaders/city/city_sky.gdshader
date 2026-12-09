shader_type sky;
// 涩谷关卡的天。12-09 晚用户：「场景天空过曝了，有点太亮了」「强化日漫赛璐璐风」→ 改成动画背景的画法：
// · 天：饱和的蓝（天顶深、地平线浅青），地平线上只留一薄层亮雾，太阳周围的亮晕收小（以前整片地平线发白）
// · 云：烘好的无缝噪声图（不现算）投到高空平面；边缘硬切（一团团扇贝边），明暗分三档平涂：朝阳的白 / 中间的淡蓝 / 云底的蓝紫
// 色调映射是线性（city_level 的 _cel_env），这里写的颜色就是屏幕上的颜色；只有太阳本体超过 1、交给辉光晕开。
// 不用 TIME：天空不变，辐射度只算一次。

uniform vec3 zenith = vec3(0.13, 0.40, 0.88);
uniform vec3 horizon = vec3(0.56, 0.76, 0.96);
uniform vec3 haze = vec3(0.70, 0.83, 0.97);
uniform vec3 ground_c = vec3(0.60, 0.67, 0.78);
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover = 0.45;
uniform float cloud_edge = 0.03;        // 云边的过渡宽度：小 = 硬边
uniform float cloud_scale = 0.30;
uniform vec2 cloud_off = vec2(0.13, 0.71);
uniform vec3 cloud_lit = vec3(0.98, 0.985, 1.0);
uniform vec3 cloud_mid = vec3(0.84, 0.89, 0.98);
uniform vec3 cloud_dark = vec3(0.62, 0.69, 0.89);
uniform float sun_size = 0.99965;
uniform float sun_energy = 40.0;

vec2 warp(vec2 uv) {
	vec2 w = vec2(texture(cloud_noise, uv * 0.37 + 0.11).r, texture(cloud_noise, uv * 0.37 + 0.53).r) - 0.5;
	return uv + w * 0.12;
}

// 云的形状：三层叠（最细那层给边缘扇贝）
float cl(vec2 uv) {
	float a = texture(cloud_noise, uv).r;
	float b = texture(cloud_noise, uv * 2.1 + 0.37).r;
	float c = texture(cloud_noise, uv * 4.7 + 0.71).r;
	return a * 0.62 + b * 0.26 + c * 0.12;
}

// 算明暗用的低频版本（明暗分档要大块、干净，不要细碎的斑）
float cl_lo(vec2 uv) {
	return texture(cloud_noise, uv).r * 0.72 + texture(cloud_noise, uv * 2.1 + 0.37).r * 0.28;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	float t = clamp(h, 0.0, 1.0);
	vec3 sky = mix(horizon, zenith, pow(t, 0.5));
	// 地平线上一薄层亮雾
	sky = mix(sky, haze, exp(-max(h, 0.0) * 18.0) * 0.35);
	if (h < 0.0) {
		sky = mix(haze, ground_c, clamp(-h * 4.0, 0.0, 1.0));
	}
	vec3 sd = LIGHT0_DIRECTION;
	float sdot = dot(d, sd);
	// 太阳周围一小圈天变亮（收小：以前那一大片把地平线洗白了）
	sky += vec3(0.30, 0.27, 0.20) * pow(max(sdot, 0.0), 60.0);
	if (h > 0.01) {
		vec2 uv = warp(d.xz / (h + 0.08) * cloud_scale * 0.18 + cloud_off);
		float n = cl(uv);
		float fade = smoothstep(0.01, 0.12, h);
		float cov = cloud_cover - 0.06 * (1.0 - smoothstep(0.05, 0.35, h));   // 低处多一点
		float aa = fwidth(n) * 0.8;
		float dens = smoothstep(cov - aa, cov + cloud_edge + aa, n);
		// 光照：往太阳方向挪一点再取一次，差值 = 朝阳面 / 背阴面
		vec2 so = normalize(sd.xz + 1e-4) * 0.02;
		float m0 = cl_lo(uv);
		float m1 = cl_lo(uv + so);
		float m2 = cl_lo(uv + so * 2.5);
		float lit = clamp(0.6 + (m0 - (m1 * 0.6 + m2 * 0.4)) * 7.0, 0.0, 1.0);
		// 云团中心厚 → 底下暗；薄的边缘透光 → 亮
		float thick = smoothstep(cov + 0.06, cov + 0.30, m0);
		float shade = clamp(lit * (1.0 - thick * 0.5) + 0.18, 0.0, 1.0);
		// 三档平涂，档与档之间是很窄的过渡（像赛璐璐的分色线）
		float s1 = smoothstep(0.40, 0.43, shade);
		float s2 = smoothstep(0.62, 0.65, shade);
		vec3 cc = mix(cloud_dark, cloud_mid, s1);
		cc = mix(cc, cloud_lit, s2);
		// 远处的云带一点天色
		cc = mix(cc, horizon, (1.0 - smoothstep(0.02, 0.25, h)) * 0.22);
		sky = mix(sky, cc, dens * fade);
	}
	sky = pow(max(sky, vec3(0.0)), vec3(2.2));     // 上面的颜色按屏幕色写的，天空着色器输出要线性
	if (AT_CUBEMAP_PASS) {
		COLOR = sky;
	} else {
		float sun = smoothstep(sun_size, sun_size + 0.0001, sdot);
		COLOR = sky + vec3(1.0, 0.97, 0.9) * sun * sun_energy + vec3(1.0, 0.95, 0.85) * pow(max(sdot, 0.0), 900.0) * 3.0;
	}
}
