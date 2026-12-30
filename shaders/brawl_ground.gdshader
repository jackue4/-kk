// 万仙乱斗（2026-12-03，scripts/brawl/brawl_level.gd）：星空下的纯平斗法场地面。
// 用户：「基于抽卡的场景的背景，地面可以是纯平面，不要水」—— 天穹沿用启灵星界（draw_sky），地面是一整片夜蓝石：
//   大块石板（8 米一块，缝很细）+ 一层很缓的明暗（SCN-12：细噪声去掉，底色提亮，原来近乎全黑）；场心刻三道法阵圆环 + 八道辐线，淡青色、慢慢呼吸；
//   远处交给环境雾融进地平线（雾色 = 星界的地平线色），所以这里不自己算远近。
// 受光（主角 / AI 的影子落得上去）；不写任何半透明。
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 base_a : source_color = vec4(0.18, 0.22, 0.37, 1.0);
uniform vec4 base_b : source_color = vec4(0.23, 0.28, 0.45, 1.0);
uniform vec4 seam_col : source_color = vec4(0.10, 0.12, 0.23, 1.0);
uniform vec4 rune_col : source_color = vec4(0.42, 0.66, 1.0, 1.0);
uniform float tile = 8.0;
uniform float rune_k = 1.0;
uniform float t = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float band(float d, float w) {
	return 1.0 - smoothstep(0.0, w, abs(d));
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 cell = floor(p / tile);
	vec2 f = fract(p / tile);
	float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float n = texture(noise_tex, p * 0.011).r;
	vec3 col = mix(base_a.rgb, base_b.rgb, clamp(0.4 * h + 0.6 * n, 0.0, 1.0));
	// 石板缝：离格边 4 ~ 10 厘米；远处按一个像素盖多少米放宽、同时变淡，缝才是连续的细线，不会断成一串闪点
	vec2 e = min(f, 1.0 - f) * tile;
	float px = max(fwidth(p.x), fwidth(p.y));
	float seam = (1.0 - smoothstep(0.035, 0.1 + px, min(e.x, e.y))) * 0.14 / (0.14 + px);
	col = mix(col, seam_col.rgb, seam * 0.85);
	// 法阵：三道圆环（外两道是双线）+ 八道辐线（只在内外环之间）
	float r = length(p);
	float ring = band(r - 58.0, 0.32) + band(r - 61.0, 0.18) * 0.6;
	ring += band(r - 128.0, 0.42) + band(r - 132.5, 0.22) * 0.6;
	ring += band(r - 206.0, 0.5) * 0.8;
	float ang = atan(p.y, p.x);
	float sd = r * abs(sin(ang * 4.0)) * 0.25;
	float spoke = band(sd, 0.22) * smoothstep(61.0, 66.0, r) * (1.0 - smoothstep(200.0, 206.0, r));
	// 环与环之间每 22.5° 一个小圆点（法阵的「星位」）
	float a8 = fract(ang / 6.2831853 * 16.0 + 0.5) - 0.5;
	float dot_r = length(vec2(a8 * 6.2831853 / 16.0 * 95.0, r - 95.0));
	float dots = band(dot_r, 1.1) * 0.8;
	float breathe = 0.75 + 0.25 * sin(t * 0.9 - r * 0.02);
	float rune = clamp(ring + spoke * 0.7 + dots, 0.0, 1.6) * breathe * rune_k;
	ALBEDO = col * (1.0 - 0.6 * clamp(rune, 0.0, 1.0));
	// 哑光：月光在石面上不能起一大片镜面高光（第一版 0.35 / 0.62，截图里像一片水面，用户说了不要水）
	ROUGHNESS = 0.94;
	SPECULAR = 0.04;
	EMISSION = rune_col.rgb * rune * 0.9 + col * 0.03;      // 底色提亮了，这份自发光按比例收，不比原来亮
}
