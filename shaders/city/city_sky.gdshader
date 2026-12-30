shader_type sky;
#include "res://shaders/city_harbor/cloud_chart.gdshaderinc"
uniform float hb_banks = 0.0;
uniform float haru_day = 0.0;
uniform sampler2D hb_air : filter_linear_mipmap, repeat_enable;
uniform sampler2D hb_ridge : filter_linear_mipmap, repeat_enable;
uniform float hb_hills = 0.0;
uniform float hb_clear = 0.0;
// 仅有房间边缘的雾幕会写入权重，其他地图和内圈保持原始天色。
uniform vec4 room_edge_haze = vec4(0.0);
// 涩谷关卡的天。12-09 晚用户：「场景天空过曝了，有点太亮了」「强化日漫赛璐璐风」→ 改成动画背景的画法：
// · 天：饱和的蓝（天顶深、地平线浅青），地平线上只留一薄层亮雾，太阳周围的亮晕收小（以前整片地平线发白）
// · 云：日夜共用离线体积云的透射、漫射和光边，按每个时段混色。无图时使用噪声。
// 不用 TIME：天空不变，辐射度只算一次。
// SKY_BANKS（PF-182，city_lite.gd 的 sky()）：手机上的涩谷。云固定走离线云图，银河本来就不开，这两大段不编进去。
// 分支不走也占寄存器，骁龙 870 上满屏天空 5.6 ms → 见 docs/性能优化。
// 12-14 氛围实验（scripts/city/city_mood.gd，负责人给了异环参考图）：加了几样只在换氛围时才有的东西，默认值 = 原来的白天：
// · 朝太阳那半边的地平线 / 中间一条色带可以另给颜色（黄昏：朝阳金橙、背阳粉紫、头顶蓝紫）
// · 太阳：本体颜色 + 一小圈 + 一大圈晕，云挡住的地方压掉；云朝太阳的那一侧描一道金边
// · 飞机云一道、月牙、稀疏的星（都不闪）
// 12-15 负责人给了一张星河夜空的参考图：「涩谷的夜晚加入一点流星划过的效果，天空环境也细腻一点」→ 夜（cosmos_k > 0）另画一整套：
// · 一条斜跨天的银河（青蓝的芯 + 紫的外沿 + 几团粉尘 + 暗尘带），四周再铺两层很淡的星云色
// · 四层星：银河里的细星尘 / 小星 / 带一点晕的亮星 / 四角星（✦，金 / 粉 / 青白），全都不闪；星的位置按立方体面分格，
//   形状按真实夹角画（不跟着投影变形）；小于一个像素的星放大到一个像素再压暗，转镜头不会一闪一闪
// · 几个小旋涡星系、一颗带十字光芒和细环的主星
// · 流星不在这里：天空着色器一用 TIME，辐射度就得每帧重算。流星是 city_mood.gd 里另一张加色的 MultiMesh。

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
// ---- 氛围 ----
uniform float mood_k = 0.0;             // 0 = 下面这组全不用（原来的白天）
uniform vec3 horizon_sun = vec3(0.56, 0.76, 0.96);   // 朝太阳那半边的地平线
uniform vec3 haze_sun = vec3(0.70, 0.83, 0.97);
uniform vec3 band = vec3(0.56, 0.76, 0.96);          // 地平线往上的一条色带（黄昏的粉）
uniform vec3 band_sun = vec3(0.56, 0.76, 0.96);
uniform float band_h = 0.16;
uniform float band_w = 0.14;
uniform float band_k = 0.0;
uniform vec3 sun_col = vec3(1.0, 0.97, 0.9);
uniform vec3 halo_col = vec3(0.30, 0.27, 0.20);      // 太阳周围一小圈
uniform float halo_pow = 60.0;
uniform vec3 wide_col = vec3(0.0);                   // 太阳周围一大圈（黄昏整片天被染暖）
uniform float wide_pow = 6.0;
uniform vec3 cloud_rim = vec3(0.0);                  // 云朝太阳那一侧的边
uniform float grad_pow = 0.5;                        // 地平线 → 天顶的过渡（小 = 很快变成天顶色）
uniform float star_k = 0.0;
uniform vec3 moon_dir = vec3(0.3, 0.6, 0.7);
uniform float moon_k = 0.0;
uniform vec3 moon_col = vec3(0.95, 0.95, 1.0);
uniform vec3 moon_halo = vec3(0.0);                  // 月亮周围一圈晕（夜里云朝月亮那一侧也跟着亮边）
uniform vec3 sky_sun = vec3(0.0);                    // 太阳在天上的方向（可以在地平线下）；零向量 = 跟主光。主光夜里归月亮用、黄昏不压到太低，所以要分开（12-16 统一时间）
uniform float trail_k = 0.0;                         // 飞机云
uniform vec3 trail_n = vec3(0.35, 0.50, -0.79);      // 飞机云所在大圆的法线
uniform vec3 trail_col = vec3(1.0, 0.92, 0.85);
// ---- 星河夜空 ----
uniform float cosmos_k = 0.0;                        // 0 = 不画
uniform vec3 mw_n = vec3(0.60, 0.18, -0.78);         // 银河所在大圆的法线
uniform float mw_w = 0.20;                           // 银河的半宽（弧度量级）
uniform float mw_k = 1.0;
uniform vec3 mw_core = vec3(0.26, 0.74, 1.0);        // 芯：青蓝
uniform vec3 mw_edge = vec3(0.40, 0.30, 0.95);       // 外沿：蓝紫
uniform vec3 mw_pink = vec3(0.95, 0.46, 0.90);       // 粉尘
uniform vec3 neb_a = vec3(0.20, 0.07, 0.34);         // 四周淡淡的星云色（紫红）
uniform vec3 neb_b = vec3(0.06, 0.22, 0.48);         // （青蓝）
uniform float star_dense = 1.0;                      // 星的多少
uniform vec3 pole_dir = vec3(-0.78, 0.55, -0.30);    // 那颗带十字光芒的主星
uniform float pole_k = 1.0;
// 积云底层的时段色。
uniform float cumulus_k = 0.0;
uniform vec3 cumulus_lit = vec3(1.0, 0.995, 0.985);
uniform vec3 cumulus_mid = vec3(0.84, 0.91, 0.99);
uniform vec3 cumulus_dark = vec3(0.68, 0.79, 0.95);

vec2 warp(vec2 uv) {
	vec2 w = vec2(texture(cloud_noise, uv * 0.37 + 0.11).r, texture(cloud_noise, uv * 0.37 + 0.53).r) - 0.5;
	return uv + w * 0.12;
}

// 云的形状：三层叠（最细那层给边缘扇贝）
float cl(vec2 uv, out float low) {
	float a = texture(cloud_noise, uv).r;
	float b = texture(cloud_noise, uv * 2.1 + 0.37).r;
	float c = texture(cloud_noise, uv * 4.7 + 0.71).r;
	// 云形和中心明暗的前两次采样坐标与导数相同，复用同一纹素，分别保留原乘加顺序。
	low = a * 0.72 + b * 0.28;
	return a * 0.62 + b * 0.26 + c * 0.12;
}

// 算明暗用的低频版本（明暗分档要大块、干净，不要细碎的斑）
float cl_lo(vec2 uv) {
	return texture(cloud_noise, uv).r * 0.72 + texture(cloud_noise, uv * 2.1 + 0.37).r * 0.28;
}

float sh21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// 方向 → 立方体的一个面内的坐标（-1..1）+ 面号；cube_dir 反过来
vec2 cube_uv(vec3 d, out float face) {
	vec3 a = abs(d);
	if (a.y >= a.x && a.y >= a.z) {
		face = d.y > 0.0 ? 0.0 : 1.0;
		return d.xz / a.y;
	}
	if (a.x >= a.z) {
		face = d.x > 0.0 ? 2.0 : 3.0;
		return d.zy / a.x;
	}
	face = d.z > 0.0 ? 4.0 : 5.0;
	return d.xy / a.z;
}

vec3 cube_dir(vec2 uv, float face) {
	if (face < 0.5) { return normalize(vec3(uv.x, 1.0, uv.y)); }
	if (face < 1.5) { return normalize(vec3(uv.x, -1.0, uv.y)); }
	if (face < 2.5) { return normalize(vec3(1.0, uv.y, uv.x)); }
	if (face < 3.5) { return normalize(vec3(-1.0, uv.y, uv.x)); }
	if (face < 4.5) { return normalize(vec3(uv.x, uv.y, 1.0)); }
	return normalize(vec3(uv.x, uv.y, -1.0));
}

// 以 c 为中心的小平面上，d 偏了多少（x 向右、y 向上，单位约等于弧度）
vec2 tang(vec3 d, vec3 c) {
	vec3 rt = normalize(vec3(-c.z, 0.0, c.x) + vec3(1e-5, 0.0, 0.0));
	vec3 up = cross(rt, c);
	vec3 v = d - c;
	return vec2(dot(v, rt), dot(v, up));
}

// 一层星：每格最多一颗。返回 (离这格那颗星的偏移 x, y, 这格的两个随机数)
vec4 star_cell(vec3 d, vec2 cuv, float face, float n, float seed) {
	vec2 c = floor(cuv * n);
	vec2 k = c + vec2(face * 37.0 + seed, seed * 1.7);
	vec2 jit = vec2(sh21(k + 3.7), sh21(k + 9.1)) * 0.6 + 0.2;
	vec3 sdir = cube_dir((c + jit) / n, face);
	return vec4(tang(d, sdir), sh21(k), sh21(k + 5.3));
}

// 星的颜色：大多青白，少数金 / 粉
vec3 star_tint(float hv) {
	vec3 c = vec3(0.86, 0.93, 1.0);
	c = mix(c, vec3(1.0, 0.88, 0.62), step(0.62, hv));
	c = mix(c, vec3(1.0, 0.74, 0.92), step(0.84, hv));
	return c;
}

// 一个小旋涡星系：gd 朝向、r0 半径、rot 转多少、sq 压扁多少
vec3 galaxy(vec3 d, vec3 gd, float r0, float rot, float sq, vec3 ca, vec3 cb) {
	vec3 g = normalize(gd);
	if (dot(d, g) < 0.96) {
		return vec3(0.0);
	}
	vec2 q = tang(d, g);
	q = mat2(vec2(cos(rot), sin(rot)), vec2(-sin(rot), cos(rot))) * q;
	q.y /= sq;
	float r = length(q) / r0;
	float th = atan(q.y, q.x);
	float arm = 0.5 + 0.5 * cos(2.0 * th - 6.5 * log(r + 0.06));
	float disk = exp(-r * r * 2.6);
	float core = exp(-r * r * 38.0);
	vec3 col = mix(ca, cb, smoothstep(0.25, 0.85, arm));
	return col * disk * (0.16 + 0.84 * smoothstep(0.30, 0.80, arm)) * (1.0 - smoothstep(0.9, 1.5, r)) + vec3(1.0, 0.92, 0.96) * core * 1.1;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	float t = clamp(h, 0.0, 1.0);
	vec3 sd = dot(sky_sun, sky_sun) > 0.25 ? sky_sun : LIGHT0_DIRECTION;
	float sdot = dot(d, sd);
	// 朝太阳的那半边（只看水平方向）：0 背阳 → 1 正对太阳
	float az = 0.0;
	if (mood_k > 0.5) {
		az = clamp(dot(normalize(d.xz + vec2(1e-5)), normalize(sd.xz + vec2(1e-5))) * 0.5 + 0.5, 0.0, 1.0);
		az = az * az * (3.0 - 2.0 * az);
	}
	vec3 hz = mix(horizon, horizon_sun, az * mood_k);
	vec3 hzh = mix(haze, haze_sun, az * mood_k);
	vec3 sky = mix(hz, zenith, pow(t, grad_pow));
	if (band_k > 0.0) {
		float bb = (t - band_h) / band_w;
		sky = mix(sky, mix(band, band_sun, az), exp(-bb * bb) * band_k);
	}
	// 地平线上一薄层亮雾
	sky = mix(sky, hzh, exp(-max(h, 0.0) * 18.0) * 0.35);
	if (h < 0.0) {
		sky = mix(hzh, ground_c, clamp(-h * 4.0, 0.0, 1.0));
	}
	// 太阳周围一小圈天变亮（收小：以前那一大片把地平线洗白了）
	vec3 blush = halo_col * pow(max(sdot, 0.0), halo_pow) + wide_col * pow(max(sdot, 0.0), wide_pow) * (1.0 - smoothstep(0.25, 0.8, h));
	if (hb_banks > 0.5 && !AT_CUBEMAP_PASS) {
		sky = 1.0 - (1.0 - min(sky, vec3(1.0))) * (1.0 - min(blush * 1.5, vec3(1.0)));      // SCN-13：滤色叠加，不冲过白，也没有分界
	} else {
		sky += blush;
	}
	float mdot = moon_halo.b > 0.0 ? max(dot(d, normalize(moon_dir)), 0.0) : 0.0;
	sky += moon_halo * pow(mdot, 60.0);
	float cloud_a = 0.0;
	float sun_visible = 1.;
	if (h > 0.01) {
		// 星、月牙、飞机云：画在云后面
#ifndef SKY_BANKS
		if (cosmos_k > 0.0) {
			float sf = smoothstep(0.02, 0.20, h) * cosmos_k;       // 贴着地平线的淡掉
			float px = length(fwidth(d)) * 0.75;                    // 一个像素大约多少弧度
			// --- 四周淡淡的星云色 ---
			vec2 nuv = d.xz / (h + 0.45);
			float a1 = texture(cloud_noise, nuv * 0.21 + 0.31).r;
			float a2 = texture(cloud_noise, nuv * 0.37 + 0.77).r;
			sky += (neb_a * smoothstep(0.42, 0.78, a1) + neb_b * smoothstep(0.46, 0.82, a2)) * sf;
			// --- 银河 ---
			vec3 mn = normalize(mw_n);
			vec3 mu = normalize(cross(mn, vec3(0.0, 1.0, 0.0)));
			vec3 mv = cross(mu, mn);
			float md = dot(d, mn);
			float ma = atan(dot(d, mu), dot(d, mv)) / 6.2831853;
			vec2 muv = vec2(ma * 3.0, md * 0.9);
			float n1 = texture(cloud_noise, muv * 1.0 + 0.21).r;
			float n2 = texture(cloud_noise, muv * 2.0 + 0.63).r;
			float n3 = texture(cloud_noise, muv * 5.0 + 0.17).r;
			float nn = n1 * 0.50 + n2 * 0.32 + n3 * 0.18;
			float bd = (md + (n1 - 0.5) * 0.16) / mw_w;
			float band0 = exp(-bd * bd);
			float core = exp(-bd * bd * 8.0);
			float body = band0 * smoothstep(0.38, 0.78, nn + core * 0.26);
			vec3 mwc = mix(mw_edge, mw_core, smoothstep(0.10, 0.80, core * (0.55 + nn)));
			mwc = mix(mwc, mw_pink, smoothstep(0.52, 0.72, n2) * (1.0 - core * 0.6) * 0.75);
			// 暗尘带：偏在带心一侧，一段一段的
			float lane = smoothstep(0.46, 0.60, n3 * 0.45 + n1 * 0.55) * exp(-(bd - 0.22) * (bd - 0.22) * 9.0);
			float mlum = body * (0.30 + 0.70 * core) * (1.0 - lane * 0.75);
			sky += (mwc * mlum + vec3(0.72, 0.95, 1.0) * pow(core, 3.0) * smoothstep(0.52, 0.82, nn) * 0.22 * (1.0 - lane)) * mw_k * sf;
			// --- 星 ---
			float face;
			vec2 cuv = cube_uv(d, face);
			vec3 stars = vec3(0.0);
#ifndef HB_LITE
			// 细星尘：银河里密，别处稀
			vec4 s = star_cell(d, cuv, face, 150.0, 11.0);
			float r = mix(0.0006, 0.0011, s.w);
			float re = max(r, px);
			stars += vec3(0.80, 0.90, 1.0) * (1.0 - smoothstep(re * 0.35, re, length(s.xy))) * step(1.0 - (0.05 + band0 * 0.45) * star_dense, s.z) * (r / re) * mix(0.35, 0.80, fract(s.z * 13.1));
#else
			// 弱机不画细星尘
			vec4 s;
			float r;
			float re;
#endif
			// 小星
			s = star_cell(d, cuv, face, 62.0, 23.0);
			r = mix(0.0010, 0.0019, s.w);
			re = max(r, px);
			stars += star_tint(fract(s.z * 7.3)) * (1.0 - smoothstep(re * 0.35, re, length(s.xy))) * step(1.0 - (0.13 + band0 * 0.16) * star_dense, s.z) * (r / re) * mix(0.30, 1.0, s.w);
			// 亮星：一个实心点 + 一小圈晕
			s = star_cell(d, cuv, face, 21.0, 41.0);
			r = mix(0.0020, 0.0032, s.w);
			float l = length(s.xy);
			stars += star_tint(fract(s.z * 5.1)) * ((1.0 - smoothstep(r * 0.5, r, l)) * 1.15 + exp(-l * l / (r * r * 9.0)) * 0.22) * step(1.0 - 0.17 * star_dense, s.z);
#ifndef HB_LITE
			// 四角星 ✦：|x|^0.5 + |y|^0.5 = 常数 的那种尖星，竖的一道长一点
			s = star_cell(d, cuv, face, 5.0, 67.0);
			r = mix(0.0075, 0.0200, s.w * s.w);
			vec2 q = abs(s.xy) * vec2(1.0, 0.74);
			float ast = sqrt(q.x) + sqrt(q.y);
			float aw = fwidth(ast) * 0.8 + 1e-4;
			l = length(s.xy);
			stars += star_tint(fract(s.z * 9.7) * 0.6 + 0.4) * ((1.0 - smoothstep(sqrt(r) - aw, sqrt(r) + aw, ast)) * 1.25 + exp(-l * l / (r * r * 0.30)) * 0.30)
					* step(1.0 - 0.17 * star_dense, s.z);
#endif
			sky += stars * sf;
#ifndef HB_LITE
			// --- 小旋涡星系 ---
			vec3 gal = galaxy(d, vec3(-0.96, 0.52, -0.12), 0.050, 0.5, 0.55, vec3(0.50, 0.30, 0.95), vec3(1.0, 0.60, 0.92));
			gal += galaxy(d, vec3(-0.42, 0.62, -0.80), 0.036, -0.7, 0.62, vec3(0.36, 0.42, 1.0), vec3(0.98, 0.66, 0.96));
			gal += galaxy(d, vec3(0.30, 0.50, -0.82), 0.030, 1.1, 0.45, vec3(0.30, 0.50, 1.0), vec3(0.70, 0.86, 1.0));
			gal += galaxy(d, vec3(0.78, 0.48, 0.28), 0.042, 2.0, 0.60, vec3(0.52, 0.30, 0.95), vec3(1.0, 0.62, 0.90));
			gal += galaxy(d, vec3(-0.20, 0.55, 0.85), 0.034, 0.2, 0.50, vec3(0.36, 0.40, 1.0), vec3(0.96, 0.70, 0.98));
			sky += gal * sf;
#endif
			// --- 主星：实心的芯 + 横竖两道长光芒 + 斜的两道短的 + 一圈细环 ---
			vec3 pd = normalize(pole_dir);
			if (pole_k > 0.0 && dot(d, pd) > 0.93) {
				vec2 pq = tang(d, pd);
				float pl = length(pq);
				vec2 pa = abs(pq);
				float ray = exp(-pa.y / 0.0011) * exp(-pa.x / 0.085) + exp(-pa.x / 0.0011) * exp(-pa.y / 0.060);
				vec2 pr = abs(mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * pq);
				ray += (exp(-pr.y / 0.0010) * exp(-pr.x / 0.022) + exp(-pr.x / 0.0010) * exp(-pr.y / 0.022)) * 0.6;
				float pw = px * 0.9 + 0.0004;
				float ring = (1.0 - smoothstep(0.0, pw, abs(pl - 0.040))) * 0.34 + (1.0 - smoothstep(0.0, pw, abs(pl - 0.058))) * 0.16 * step(0.0, pq.x * 0.6 + pq.y);
				float pcore = (1.0 - smoothstep(0.0040, 0.0052, pl)) * 1.5 + exp(-pl * pl / 0.00016) * 0.55 + exp(-pl * pl / 0.0030) * 0.16;
				sky += (vec3(1.0, 0.95, 0.86) * (pcore + ray) + vec3(0.72, 0.84, 1.0) * ring) * pole_k * sf;
			}
		}
#endif
		if (star_k > 0.0) {
			vec2 suv = d.xz / (h + 0.35) * 46.0;
			vec2 sc = floor(suv);
			float hv = sh21(sc);
			vec2 sp = fract(suv) - 0.5 - (vec2(sh21(sc + 3.7), sh21(sc + 9.1)) - 0.5) * 0.6;
			float sr = mix(0.035, 0.085, sh21(sc + 5.3));
			float st = (1.0 - smoothstep(sr * 0.5, sr, length(sp))) * step(0.90, hv);
			sky += vec3(0.95, 0.96, 1.0) * st * star_k * smoothstep(0.10, 0.45, h);
		}
		if (moon_k > 0.0) {
			vec3 md = normalize(moon_dir);
			float m0 = dot(d, md);
			float disc = smoothstep(0.99965, 0.99972, m0);
			// 月牙：再减掉旁边偏一点的一个圆
			vec3 md2 = normalize(md + cross(md, vec3(0.0, 1.0, 0.0)) * 0.012 + vec3(0.0, 0.006, 0.0));
			float cut = smoothstep(0.99962, 0.99969, dot(d, md2));
			sky += moon_col * (disc * (1.0 - cut) * 1.15 + pow(max(m0, 0.0), 2500.0) * 0.10) * moon_k;
		}
		if (trail_k > 0.0) {
			vec3 tn = normalize(trail_n);
			float dist = abs(dot(d, tn));
			// 沿线的位置：机头在 0，尾巴往后越拉越宽、越淡
			vec3 tu = normalize(cross(tn, vec3(0.0, 1.0, 0.0)));
			vec3 tv = cross(tn, tu);
			float along = atan(dot(d, tu), dot(d, tv)) / 1.4 + 0.25;
			float al = clamp(along, 0.0, 1.0);
			float w = mix(0.0016, 0.0065, al);
			float line = (1.0 - smoothstep(w * 0.55, w, dist)) * step(0.0, along) * (1.0 - smoothstep(0.55, 1.0, along));
			sky = mix(sky, trail_col, line * trail_k * mix(1.0, 0.45, al));
		}
#ifndef SKY_BANKS
		if (hb_banks < .5) {
		vec2 uv = warp(d.xz / (h + 0.08) * cloud_scale * 0.18 + cloud_off);
		float m0;
		float n = cl(uv, m0);
		float fade = smoothstep(0.01, 0.12, h);
		float cov = cloud_cover - 0.06 * (1.0 - smoothstep(0.05, 0.35, h));   // 低处多一点
		float aa = fwidth(n) * 0.8;
		float dens = smoothstep(cov - aa, cov + cloud_edge + aa, n);
		// 光照：往太阳方向挪一点再取一次，差值 = 朝阳面 / 背阴面
		vec2 so = normalize(sd.xz + 1e-4) * 0.02;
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
		// 朝太阳的云边：薄的地方透出一道亮边（离太阳越近越亮）
		float rim = (1.0 - smoothstep(cov + 0.02, cov + 0.11, n)) * pow(max(max(sdot, 0.0), mdot * clamp(moon_halo.b * 4.6, 0.0, 1.0)), 3.0);
		cc += cloud_rim * rim;
		// 远处的云带一点天色
		cc = mix(cc, hz, (1.0 - smoothstep(0.02, 0.25, h)) * 0.22);
		cloud_a = dens * fade;
		sky = mix(sky, cc, cloud_a);
		}
#endif
	}
	if (hb_banks > .5 && h > -.052) {
		vec3 bank = textureLod(hb_air, hb_cloud_chart(d), 0.).rgb;
		float toward = pow(max(0., sdot), 5.);
		float limb = smoothstep(.014, .23, h);
		// SCN-12 晴空：天边浅青，往上很快转成透亮的湛蓝，天顶深一档。
		vec3 air = mix(vec3(.735,.90,.99),vec3(.30,.635,.975),smoothstep(-.02,.22,h));
		air = mix(air,vec3(.125,.455,.925),smoothstep(.12,.52,h));
		air = mix(air,vec3(.07,.335,.83),smoothstep(.45,1.,h));
		air += vec3(.13,.105,.06)*toward;
		// 云图里存的是软密度，在这里收边：放大几倍边缘仍然干净。靠近天顶时整片往里缩，不糊成雾。
		float density = bank.r - .72*smoothstep(.66,.87,h);
		float opacity = max(smoothstep(.36,.64,density)*.97,density*.5) * smoothstep(.0,.05,h);
		// 白云只分两档：亮面纯白，背光面是浅天蓝，不出灰底。
		vec3 puff = mix(vec3(.735,.845,.975),vec3(1.,.998,.99),smoothstep(.30,.86,bank.g));
		puff += bank.b*vec3(.04,.034,.02)*(.3+toward);
		// 傍晚的云底、朝阳面与远处低云使用当前时段的色板，足够厚时遮星。
		float low_bank = cumulus_k*(1.-smoothstep(.07,.44,h));
		vec3 dark = mix(cloud_dark,cumulus_dark,low_bank);
		vec3 middle = mix(cloud_mid,cumulus_mid,low_bank);
		vec3 highlights = mix(cloud_lit,cumulus_lit,low_bank);
		vec3 tinted = mix(dark,middle,smoothstep(.31,.79,bank.g));
		tinted = mix(tinted,highlights,smoothstep(.73,.965,bank.g));
		tinted += cloud_rim * bank.b*(.13+toward+mdot*.32);
		tinted = mix(tinted,hz,(1.-az)*.096);
		sky = mix(sky,air,hb_clear*smoothstep(-.05,.012,h));
		vec3 bank_color = mix(tinted,puff,hb_clear);
		sky = mix(sky,bank_color,opacity*(.52+.48*limb));
		cloud_a = opacity;
	}
	// 远处山脊在海的外沿，夜里与当前雾色一起收暗。
	if (hb_hills > 0.001 && h < 0.25 && h > -0.04) {
		// Four strips of measured relief. Padding on either side is copied from
		// the neighboring strip so looking across a meridian never leaves a seam.
		float bearing = (atan(d.x,d.z+0.00001) + 0.75) / (2.0*PI) + 0.5;
		float band_u = fract(bearing)*4.0;
		float distant = 1.0+.176*smoothstep(.075,.153,abs(.4143-fract(bearing)));
		float row = clamp((.235 - h*distant) / .255, .002, .997);
		vec2 ruv = (vec2(fract(band_u)*1020.,floor(band_u)*256. + row*252.)+2.)/1024.;
		vec4 range_c = textureLod(hb_ridge,ruv,0.0);
		vec3 twilight = mix(haze,hzh,.38+.38*az);
		vec3 dusk_back = range_c.rgb*twilight*vec3(.785,.82,1.16)+twilight*vec3(.079,.051,.117);
		vec3 mountains = mix(dusk_back,range_c.rgb,hb_clear);
		float air_light = .133+.40*hb_clear+.079*pow(max(sdot,0.),3.)+.233*(1.-smoothstep(-.022,.126,h));
		vec3 blue_shift = mix(twilight,vec3(.60,.80,.97),hb_clear);
		mountains=mix(mountains*mix(vec3(1.),vec3(1.30,1.25,1.28),hb_clear),blue_shift,air_light);
		float ridge_mask = range_c.a*hb_hills*smoothstep(-.021,-.008,h)*(1.-smoothstep(.224,.235,h));
		// 海面尽头与山脚落在相同的雾色上，日落时远山完全遮住日轮。
		vec3 coast_air = mix(twilight*.72,vec3(.52,.76,.94),hb_clear);
		mountains = mix(mountains,coast_air,(1.-smoothstep(-.016,.032,h))*.48);
		sun_visible = 1.-ridge_mask;
		sky = mix(sky,mountains,ridge_mask);
		
	}
	// 同一片晴空连续掠过樱丘，近地面只加一点由花色反弹的暖光。
	sky += vec3(.025,.009,.008)*haru_day*(1.-smoothstep(.02,.24,h))*smoothstep(-.04,.01,h);
	// 远地会被雾染成单色，天空下半球也要接上同一种雾色，避免高空露出矩形地图轮廓。
	// 只对地平线以上的小段做渐变，保留上方的星空、夕照和云层。
	if (room_edge_haze.a > 0.0) {
		sky = mix(sky, room_edge_haze.rgb, room_edge_haze.a * (1.0 - smoothstep(0.0, 0.14, EYEDIR.y)));
	}
	// SCN-13 涩谷的太阳。原来日轮外还有一圈直径近 6 度的纯白，辉光再往外推，远看是一块过曝的白圆斑。
	// 改成：光晕用滤色叠加，越近日轮越亮但不到纯白；日轮本身小而清楚。
	float disc = 0.0;
	if (hb_banks > 0.5 && !AT_CUBEMAP_PASS) {
		float off = sqrt(max(2.0 - 2.0 * sdot, 0.0));      // 离日心多少弧度
		float seen = sun_visible * (1.0 - cloud_a * 0.902 * mood_k) * step(0.0, h) * clamp(sun_energy, 0.0, 1.0);
		vec3 warm = mix(vec3(1.0, 0.95, 0.85), sun_col, mood_k);
		sky = 1.0 - (1.0 - sky) * (1.0 - warm * seen * (0.56 * exp(-off * 24.0) + 0.20 * exp(-off * 6.5)));
		disc = (1.0 - smoothstep(0.0195, 0.0215, off)) * seen;
		sky = mix(sky, mix(vec3(1.0), warm, 0.35), disc);
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	sky = pow(max(sky, vec3(0.0)), vec3(2.2));     // 上面的颜色按屏幕色写的，天空着色器输出要线性；网页档直接当屏幕色（同 tt_sky）
#endif
	if (AT_CUBEMAP_PASS) {
		COLOR = sky;
	} else if (hb_banks > 0.5) {
		COLOR = sky * (1.0 + 0.45 * disc);      // 日轮只比屏幕白亮一点，带一圈淡淡的辉光
	} else {
		float sun = smoothstep(sun_size, sun_size + 0.0001, sdot);
		float occ = sun_visible * (1.0 - cloud_a * 0.902 * mood_k) * step(0.0, h);      // 落到地平线下的太阳不画
		COLOR = sky + (sun_col * sun * sun_energy + vec3(1.0, 0.95, 0.85) * mix(vec3(1.0), sun_col, mood_k) * pow(max(sdot, 0.0), 900.0) * 3.0) * occ;
	}
}
