shader_type sky;
// 超能学院大厅的天：一天里的颜色全由 scripts/academy/ac_daynight.gd 按钟点推进来（清晨 / 白天 / 黄昏 / 夜）。
// 画法照涩谷那张（平涂三档的硬边云），再加：地平线上一圈大积雨云、脚下的云海、太阳 / 月亮、星空，飞高了混成宇宙（mix_b）。
// 不用 TIME（天只在参数变的时候重画）。颜色都写屏幕色。

uniform vec3 zenith = vec3(0.13, 0.40, 0.90);
uniform vec3 mid = vec3(0.36, 0.64, 0.97);
uniform vec3 horizon = vec3(0.70, 0.88, 1.0);
uniform vec3 sea_a = vec3(0.93, 0.97, 1.0);            // 云海的亮处 / 暗处
uniform vec3 sea_b = vec3(0.72, 0.82, 0.97);
uniform vec3 cloud_lit = vec3(1.0, 1.0, 1.0);
uniform vec3 cloud_mid = vec3(0.86, 0.91, 0.99);
uniform vec3 cloud_dark = vec3(0.66, 0.74, 0.93);
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.6);
uniform vec3 sun_col = vec3(1.0, 0.96, 0.86);
uniform float sun_k = 1.0;
uniform vec3 moon_dir = vec3(-0.4, 0.55, -0.7);
uniform float moon_k = 0.0;
uniform float star_k = 0.0;
uniform float mix_b = 0.0;
uniform vec2 cloud_off = vec2(0.13, 0.71);
uniform float cover = 0.53;
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;

vec2 warp(vec2 uv) {
	vec2 w = vec2(texture(cloud_noise, uv * 0.37 + 0.11).r, texture(cloud_noise, uv * 0.37 + 0.53).r) - 0.5;
	return uv + w * 0.12;
}

float cl(vec2 uv) {
	return texture(cloud_noise, uv).r * 0.62 + texture(cloud_noise, uv * 2.1 + 0.37).r * 0.26 + texture(cloud_noise, uv * 4.7 + 0.71).r * 0.12;
}

float cl_lo(vec2 uv) {
	return texture(cloud_noise, uv).r * 0.72 + texture(cloud_noise, uv * 2.1 + 0.37).r * 0.28;
}

float h2(vec2 p) {
	ivec2 q = ivec2(floor(p));
	int n = q.x * 374761393 + q.y * 668265263;
	n = (n ^ (n >> 13)) * 1274126177;
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0;
}

float stars(vec3 d) {
	// 立方体投影分格，每格最多一颗
	vec3 a = abs(d);
	vec2 uv;
	float f;
	if (a.y >= a.x && a.y >= a.z) { uv = d.xz / a.y; f = 1.0; }
	else if (a.x >= a.z) { uv = d.zy / a.x; f = 2.0; }
	else { uv = d.xy / a.z; f = 3.0; }
	vec2 g = uv * 46.0 + f * 100.0;
	vec2 id = floor(g);
	float r = h2(id);
	if (r < 0.72) {
		return 0.0;
	}
	vec2 c = vec2(h2(id + 17.0), h2(id + 31.0)) * 0.7 + 0.15;
	float s = mix(0.035, 0.085, pow(h2(id + 7.0), 4.0));
	vec2 q = abs(fract(g) - c);
	float star = min(q.x + q.y * 3.0, q.y + q.x * 3.0);      // 四芒
	return (1.0 - smoothstep(s * 0.6, s, star)) * mix(0.5, 1.0, h2(id + 3.0));
}

vec3 tone3(float shade) {
	vec3 c = mix(cloud_dark, cloud_mid, smoothstep(0.40, 0.43, shade));
	return mix(c, cloud_lit, smoothstep(0.62, 0.65, shade));
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	float t = clamp(h, 0.0, 1.0);
	vec3 sky = mix(horizon, mid, smoothstep(0.0, 0.22, t));
	sky = mix(sky, zenith, smoothstep(0.12, 0.75, t));
	// 星空（夜里）+ 一条淡淡的银河
	if (star_k > 0.01 && h > -0.05) {
		float mw = exp(-pow(dot(d, normalize(vec3(0.5, 0.45, -0.74))) * 3.2, 2.0));
		float n = texture(cloud_noise, d.xz * 0.35 + d.y * 0.2).r;
		sky += vec3(0.30, 0.22, 0.52) * mw * smoothstep(0.35, 0.75, n) * star_k * 0.55;
		sky += vec3(0.9, 0.95, 1.0) * stars(d) * star_k * smoothstep(-0.02, 0.18, h);
	}
	// 太阳周围
	float sd = dot(d, normalize(sun_dir));
	sky += sun_col * (pow(max(sd, 0.0), 48.0) * 0.22 + pow(max(sd, 0.0), 6.0) * 0.10) * sun_k;
	// 月亮：一轮大的，硬边，带两块环形山
	float md = dot(d, normalize(moon_dir));
	if (moon_k > 0.01) {
		vec3 mz = normalize(moon_dir);
		vec3 mx = normalize(cross(vec3(0.0, 1.0, 0.0), mz));
		vec3 my = cross(mz, mx);
		vec2 mp = vec2(dot(d, mx), dot(d, my)) / 0.062;
		float mr = length(mp);
		sky += vec3(0.50, 0.58, 0.95) * pow(max(md, 0.0), 90.0) * 0.35 * moon_k;
		if (md > 0.0) {
			float disc = 1.0 - smoothstep(0.985, 1.0, mr);
			float cr = max(1.0 - smoothstep(0.20, 0.22, length(mp - vec2(0.3, 0.25))), 1.0 - smoothstep(0.30, 0.32, length(mp - vec2(-0.32, -0.2))));
			cr = max(cr, 1.0 - smoothstep(0.12, 0.14, length(mp - vec2(0.25, -0.45))));
			vec3 mc = mix(vec3(1.0, 0.98, 0.90), vec3(0.88, 0.88, 0.96), cr);
			float ring = smoothstep(1.16, 1.18, mr) * (1.0 - smoothstep(1.20, 1.22, mr));
			sky = mix(sky, mc, disc * moon_k);
			sky += vec3(0.7, 0.8, 1.0) * ring * 0.35 * moon_k;
		}
	}
	vec2 sl = normalize(sun_dir.xz + 1e-4);
	// 高空的云
	if (h > 0.02) {
		vec2 uv = warp(d.xz / (h + 0.10) * 0.052 + cloud_off);
		float n = cl(uv);
		float cov = cover + 0.05;
		float aa = fwidth(n) * 0.8;
		float dens = smoothstep(cov - aa, cov + 0.03 + aa, n) * smoothstep(0.10, 0.30, h);
		float m0 = cl_lo(uv);
		float lit = clamp(0.6 + (m0 - cl_lo(uv + sl * 0.03)) * 7.0, 0.0, 1.0);
		float thick = smoothstep(cov + 0.06, cov + 0.30, m0);
		sky = mix(sky, tone3(clamp(lit * (1.0 - thick * 0.5) + 0.18, 0.0, 1.0)), dens);
	}
	// 地平线上的大积雨云：两层（远的矮、淡，近的高、白）
	float az = atan(d.x, -d.z) / 6.2831853;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		float big = texture(cloud_noise, vec2(az * (3.0 - fi) + 0.21 + fi * 0.37 + cloud_off.x * (0.3 + fi * 0.3), 0.17 + fi * 0.41)).r;
		float puff = texture(cloud_noise, vec2(az * 11.0 + fi * 0.3 + cloud_off.x * (0.3 + fi * 0.3) * 4.0, h * 2.4 + 0.3)).r;
		float fine = texture(cloud_noise, vec2(az * 29.0, h * 6.0 + fi * 0.5)).r;
		float top = mix(0.05, 0.02, fi) + smoothstep(0.42, 0.72, big) * mix(0.26, 0.20, fi) + (puff - 0.5) * 0.14 + (fine - 0.5) * 0.04;
		float aa = fwidth(top - h) * 0.9;
		float dens = smoothstep(-aa, aa, top - h);
		float dep = (top - h) / max(top + 0.02, 0.05);
		float sh = clamp(0.95 - dep * 0.75 + (puff - 0.5) * 0.9 + dot(normalize(vec2(d.x, d.z)), sl) * 0.12, 0.0, 1.0);
		vec3 cc = tone3(sh);
		cc = mix(cc, horizon, (1.0 - smoothstep(0.0, 0.14, h)) * 0.55 + (1.0 - fi) * 0.28);
		sky = mix(sky, cc, dens * smoothstep(-0.02, 0.01, h));
	}
	// 脚下的云海
	if (h < 0.02) {
		float hh = max(-h, 0.0);
		vec2 uv = warp(d.xz / (hh + 0.09) * 0.045 - cloud_off * 0.7);
		float n = cl(uv);
		float s1 = smoothstep(0.46, 0.49, n);
		float s2 = smoothstep(0.56, 0.59, n);
		vec3 cc = mix(sea_b, mix(sea_a, sea_b, 0.4), s1);
		cc = mix(cc, sea_a, s2);
		cc = mix(horizon, cc, smoothstep(0.0, 0.20, hh) * 0.9);
		sky = mix(sky, cc, smoothstep(0.02, -0.004, h));
	}
	// 太阳本体
	float sun = smoothstep(0.99940, 0.99950, sd) * sun_k;
	vec3 c = sky;
	// 宇宙
	if (mix_b > 0.001) {
		vec3 sp = mix(vec3(0.03, 0.04, 0.12), vec3(0.09, 0.06, 0.22), smoothstep(-0.6, 0.6, d.y));
		float nb = texture(cloud_noise, d.xz * 0.28 + d.y * 0.31).r;
		sp += vec3(0.20, 0.10, 0.36) * smoothstep(0.48, 0.80, nb) + vec3(0.06, 0.16, 0.34) * smoothstep(0.30, 0.10, nb);
		sp += vec3(0.95, 0.97, 1.0) * stars(d);
		c = mix(c, sp, mix_b);
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	c = pow(max(c, vec3(0.0)), vec3(2.2));
#endif
	if (!AT_CUBEMAP_PASS) {
		c += sun_col * sun * 14.0 * (1.0 - mix_b) * step(0.0, h);
	}
	COLOR = c;
}
