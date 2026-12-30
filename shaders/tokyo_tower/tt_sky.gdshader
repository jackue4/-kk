shader_type sky;
// 仅有房间边缘的雾幕会写入权重，其他地图和内圈保持原始天色。
uniform vec4 room_edge_haze = vec4(0.0);
// TT-01 东京铁塔夜景的天（2026-12-11，参考图：紫红夜空、粉紫地平线、动漫过场画风）。
// · 天：天顶深蓝 → 中段蓝紫 → 低处品红 → 地平线一道亮粉（城市的光把雾照亮了）；朝 glow_dir 那边更粉更亮、背面偏蓝紫
// · 星：方向哈希出来的硬边小点（不闪：天空不用 TIME，辐射度只算一次）
// · 云：烘好的无缝噪声图投到高空平面，横向拉长成一缕缕；边缘硬切，三档平涂（受光的粉 / 中间的紫 / 云底的深紫）
// 色调映射是线性（tt_level 的 _cel_env），这里写的颜色就是屏幕色，最后 pow 2.2 转线性给天空输出。

uniform vec3 zenith = vec3(0.08, 0.09, 0.34);
uniform vec3 upper = vec3(0.21, 0.17, 0.54);
uniform vec3 low = vec3(0.54, 0.27, 0.68);
uniform vec3 horizon = vec3(0.98, 0.50, 0.72);
uniform vec3 ground_c = vec3(0.26, 0.19, 0.44);
uniform vec3 glow_dir = vec3(-0.6, 0.0, -0.8);
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover = 0.56;
uniform float cloud_scale = 0.32;
uniform vec2 cloud_off = vec2(0.41, 0.17);
uniform vec3 cloud_lit = vec3(0.98, 0.62, 0.82);
uniform vec3 cloud_mid = vec3(0.62, 0.40, 0.80);
uniform vec3 cloud_dark = vec3(0.30, 0.22, 0.58);
uniform float star_k = 1.0;

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float cl(vec2 uv) {
	float a = texture(cloud_noise, uv).r;
	float b = texture(cloud_noise, uv * 2.3 + 0.37).r;
	float c = texture(cloud_noise, uv * 5.1 + 0.71).r;
	return a * 0.6 + b * 0.27 + c * 0.13;
}

float cl_lo(vec2 uv) {
	return texture(cloud_noise, uv).r * 0.72 + texture(cloud_noise, uv * 2.3 + 0.37).r * 0.28;
}

// 星：把方向放进 3D 格子，每格最多一颗；离格内随机点的角距离小于半径就是星（硬边 + 一点点白芯）
vec3 stars(vec3 d) {
	vec3 acc = vec3(0.0);
	for (int l = 0; l < 2; l++) {
		float sc = l == 0 ? 90.0 : 190.0;
		vec3 p = d * sc;
		vec3 c = floor(p);
		float h = hash3(c + float(l) * 17.0);
		if (h < (l == 0 ? 0.06 : 0.05)) {      // SCN-12：星减到原来的三成多，疏朗一点，不再像一片雪花噪点
			vec3 sp = c + vec3(hash3(c + 1.3), hash3(c + 2.7), hash3(c + 5.1));
			vec3 sd = normalize(sp / sc);
			float ang = acos(clamp(dot(d, sd), -1.0, 1.0));
			float r = (l == 0 ? 0.0021 : 0.0013) * (0.6 + h * 10.0);
			float core = 1.0 - smoothstep(r * 0.85, r, ang);
			vec3 tint = mix(vec3(1.0, 0.86, 0.95), vec3(0.78, 0.86, 1.0), hash3(c + 9.0));
			acc += tint * core * (l == 0 ? 1.0 : 0.7);
		}
	}
	return acc;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	float t = clamp(h, 0.0, 1.0);
	vec3 gd = normalize(vec3(glow_dir.x, 0.0, glow_dir.z));
	float face = dot(normalize(vec3(d.x, 0.0, d.z) + 1e-5), gd) * 0.5 + 0.5;     // 1 = 朝城市最亮那边
	// 天的渐变（四段）
	vec3 sky = mix(horizon, low, smoothstep(0.0, 0.10, t));
	sky = mix(sky, upper, smoothstep(0.08, 0.36, t));
	sky = mix(sky, zenith, smoothstep(0.30, 0.85, t));
	// 方位：朝亮的那边地平线更粉更高，背面收成蓝紫
	vec3 cool = vec3(0.34, 0.28, 0.70);
	float hb = exp(-max(h, 0.0) * mix(9.0, 4.5, face));
	sky = mix(sky, mix(cool, horizon, face), hb * mix(0.45, 0.25, face));
	sky += vec3(0.20, 0.05, 0.10) * pow(face, 3.0) * exp(-max(h, 0.0) * 6.0);
	if (h < 0.0) {
		sky = mix(sky, ground_c, smoothstep(0.0, 0.09, -h));      // SCN-12：从地平线接着往下化进雾色，不再横着一道硬线
	}
	// 星（高处多、低处被城市光吃掉）
	if (h > 0.05) {
		sky += stars(d) * smoothstep(0.08, 0.45, h) * star_k * 0.85;
	}
	// 云：横向拉长的一缕缕
	if (h > 0.012) {
		vec2 pl = d.xz / (h + 0.06) * cloud_scale * 0.16;
		vec2 uv = vec2(pl.x * 0.45, pl.y * 1.25) + cloud_off;
		uv += (vec2(texture(cloud_noise, uv * 0.31 + 0.11).r, texture(cloud_noise, uv * 0.31 + 0.53).r) - 0.5) * 0.14;
		float n = cl(uv);
		float fade = smoothstep(0.012, 0.10, h) * (1.0 - smoothstep(0.55, 0.9, h) * 0.6);
		float cov = cloud_cover - 0.05 * (1.0 - smoothstep(0.04, 0.3, h));
		float aa = fwidth(n) * 0.8;
		float dens = smoothstep(cov - aa, cov + 0.025 + aa, n);
		// 受光：往城市那边挪一点再取一次（城市的粉光从下面、从 glow_dir 照上来）
		vec2 so = normalize(gd.xz + 1e-4) * 0.022;
		float m0 = cl_lo(uv);
		float m1 = cl_lo(uv + so);
		float lit = clamp(0.55 + (m0 - m1) * 8.0 + (face - 0.5) * 0.5, 0.0, 1.0);
		float thick = smoothstep(cov + 0.05, cov + 0.28, m0);
		float shade = clamp(lit * (1.0 - thick * 0.45) + 0.12, 0.0, 1.0);
		vec3 cc = mix(cloud_dark, cloud_mid, smoothstep(0.38, 0.41, shade));
		cc = mix(cc, cloud_lit, smoothstep(0.64, 0.67, shade));
		// 低处的云被地平线的光染粉
		cc = mix(cc, horizon, (1.0 - smoothstep(0.02, 0.22, h)) * 0.30);
		sky = mix(sky, cc, dens * fade);
	}
	// 上面按屏幕色写的：Forward+ 的天空输出要线性；网页档（兼容渲染）不做线性化，直接给（不然天顶发黑、地平线过饱和）
	// 远地会被雾染成单色，天空下半球也要接上同一种雾色，避免高空露出矩形地图轮廓。
	// 只对地平线以上的小段做渐变，保留上方的星空、夕照和云层。
	if (room_edge_haze.a > 0.0) {
		sky = mix(sky, room_edge_haze.rgb, room_edge_haze.a * (1.0 - smoothstep(0.0, 0.14, EYEDIR.y)));
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	sky = pow(max(sky, vec3(0.0)), vec3(2.2));
#endif
	COLOR = sky;
}
