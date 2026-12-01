shader_type canvas_item;
render_mode blend_add;
// 启灵「合成」（2026-11-27，scripts/inherit/draw_vessel.gd 画）：丹炉里的材料被卷进炉口的漩涡、化成一炉流动的光，再从炉口往上冒一柱火、凝成一团光。
// 用户原话：「点击合成，所有资源合成在一起，做一个炫酷的shader效果」。
// 一块矩形盖住炉口 + 炉口上方：炉口椭圆里 = 漩涡状的液光（螺旋带 + 噪声 + 中心越来越亮的热芯，带一点热浪扭动），炉口上方 = 往上窜的一柱火（越往上越窄、越淡）。
// 加色混合；不读屏幕；噪声查 fx/cine/cine_noise.png（手机档别现算噪声）。古魂加持 = boost：颜色往紫火偏。没有闪电 / 裂纹。

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 rect_px = vec2(600.0, 600.0);      // 这块矩形多大（像素）
uniform vec2 mouth_px = vec2(300.0, 450.0);     // 炉口椭圆中心（矩形内像素）
uniform vec2 mouth_r = vec2(230.0, 58.0);       // 炉口半径
uniform float plume_h = 420.0;                  // 火柱最高多高
uniform float prog = 0.0;                       // 合成进度 0..1
uniform float boost = 0.0;                      // 古魂加持 0..1（紫火）
uniform float t = 0.0;
uniform vec3 col_a : source_color = vec3(1.0, 0.72, 0.3);
uniform vec3 col_b : source_color = vec3(0.74, 0.42, 1.0);

void fragment() {
	vec2 px = UV * rect_px;
	vec2 lp = px - mouth_px;
	vec3 base = mix(col_a, col_b, boost * 0.85);
	vec3 hot = mix(vec3(1.0, 0.96, 0.82), vec3(0.98, 0.86, 1.0), boost * 0.6);
	float p = clamp(prog, 0.0, 1.0);
	// ---- 炉口里的漩涡液光 ----
	vec2 e = lp / mouth_r;
	// 热浪：按噪声把采样点轻轻扭一下（越到后面扭得越凶）
	vec2 wob = (textureLod(noise_tex, px / 512.0 * 1.3 + vec2(0.0, t * 0.35), 0.0).rg - 0.5) * (0.06 + 0.12 * p);
	vec2 ew = e + wob;
	float r = length(ew);
	float inside = 1.0 - smoothstep(0.86, 1.0, r);
	float ang = atan(ew.y, ew.x);
	float sw = ang + (2.0 + 9.0 * p) * (1.0 - r) + t * (1.2 + 4.0 * p);
	float band = 0.5 + 0.5 * sin(sw * 3.0 + r * 13.0 - t * 7.0);
	float n = textureLod(noise_tex, vec2(sw * 0.159, r * 0.7 - t * 0.35), 0.0).r;
	float liq = inside * (0.18 + 0.82 * p) * (0.35 + 0.65 * band * n * 1.6);
	float core = exp(-r * r * mix(9.0, 2.6, p)) * smoothstep(0.1, 0.8, p);
	vec3 c = base * liq * 1.5 + hot * core * 1.9;
	// 炉口边一圈亮（液面贴着炉壁）
	c += base * (1.0 - smoothstep(0.0, 0.12, abs(r - 0.9))) * 0.35 * p;
	// ---- 炉口上方往上窜的一柱火 ----
	float up = -lp.y;
	float h = clamp(up / plume_h, 0.0, 1.0);
	float wdt = mouth_r.x * (0.62 * (1.0 - h) * (1.0 - h) + 0.05) * (0.6 + 0.4 * p);
	float fn = textureLod(noise_tex, vec2(lp.x / mouth_r.x * 0.45 + 0.2, h * 1.1 - t * 1.5), 0.0).r;
	float fn2 = textureLod(noise_tex, vec2(lp.x / mouth_r.x * 0.9 + 0.7, h * 2.3 - t * 2.4), 0.0).g;
	float wx = abs(lp.x + (fn - 0.5) * mouth_r.x * 0.35 * h) / max(wdt, 1.0);
	float body = (1.0 - smoothstep(0.35, 1.0, wx + (fn2 - 0.5) * 0.5)) * step(0.0, up + mouth_r.y * 0.6);
	float plume = body * pow(1.0 - h, 1.4) * smoothstep(0.15, 0.75, p) * (0.55 + 0.45 * fn);
	c += mix(base, hot, (1.0 - wx) * 0.6) * plume * 1.75;
	COLOR = vec4(c, 1.0);
}
