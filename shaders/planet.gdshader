// 主城头顶的星球（2026-11-26 星球飞行，scripts/hub_planets.gd）：一个球，表面按物体空间法线做等距柱状取样，
// 噪声查烘好的 cine_noise.png（手机上别现算噪声，见 mobile-fullscreen-shader-cost），自转、按日光方向分昼夜、边缘一圈大气。
// 不受场景光照 / 雾（离主城上千米，雾会把它吃掉），自己算一道简单的漫反射。
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec4 col_deep : source_color = vec4(0.10, 0.25, 0.40, 1.0);   // 低处（海 / 深沙 / 暗基座）
uniform vec4 col_low : source_color = vec4(0.30, 0.55, 0.30, 1.0);    // 中间（陆地）
uniform vec4 col_high : source_color = vec4(0.90, 0.80, 0.50, 1.0);   // 高处（山 / 沙脊 / 冰）
uniform vec4 col_atm : source_color = vec4(0.60, 0.80, 1.00, 1.0);    // 大气边缘
uniform vec4 col_glow : source_color = vec4(1.00, 0.70, 0.30, 1.0);   // 夜面的光点（城池 / 机关 / 剑光）
uniform float sea = 0.45;          // 低于它算「低处」
uniform float glow_amt = 0.0;
uniform float band = 0.0;          // 沙丘那样的纬向条纹
uniform float spin = 0.015;        // 自转（弧度 / 秒）
uniform float lock = 0.0;          // 境界不够：压暗、去饱和
uniform vec3 sun_dir = vec3(0.45, 0.55, 0.70);

varying vec3 o_n;

// 兼容渲染器（网页 / 手机）把 ALBEDO 当 sRGB、source_color 参数也不转线性：光照的乘法要在线性空间做，算完再转回去，
// 不然暗面 / 边缘压得比桌面黑得多（见 web-renderer-color-space）
vec3 to_lin(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return pow(max(c, vec3(0.0)), vec3(2.2));
#else
	return c;
#endif
}

void vertex() {
	o_n = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(o_n);
	float a = TIME * spin;
	float c = cos(a);
	float s = sin(a);
	vec3 q = vec3(c * n.x - s * n.z, n.y, s * n.x + c * n.z);
	vec2 uv = vec2(atan(q.z, q.x) / 6.2831853, asin(clamp(q.y, -1.0, 1.0)) / 3.1415927);
	// 横向倍数取整数：经度接缝两边取到同一个值
	float h = texture(noise_tex, uv * vec2(2.0, 1.0)).r * 0.62 + texture(noise_tex, uv * vec2(5.0, 2.5) + vec2(0.31, 0.17)).r * 0.38;
	h += sin(uv.y * 70.0 + h * 9.0) * 0.05 * band;
	vec3 cd = to_lin(col_deep.rgb);
	vec3 col;
	if (h < sea) {
		col = mix(cd * 0.75, cd, smoothstep(sea - 0.25, sea, h));
	} else {
		col = mix(to_lin(col_low.rgb), to_lin(col_high.rgb), smoothstep(sea + 0.05, sea + 0.32, h));
	}
	// 昼夜：世界空间法线对日光
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float lit = clamp(dot(wn, normalize(sun_dir)) * 0.85 + 0.3, 0.16, 1.05);
	col *= lit;
	// 夜面的光点：只亮在陆地上的一些细碎处
	float spot = smoothstep(0.62, 0.7, texture(noise_tex, uv * vec2(9.0, 4.5) + vec2(0.53, 0.29)).r) * step(sea, h);
	col += to_lin(col_glow.rgb) * spot * glow_amt * (1.0 - smoothstep(0.2, 0.7, lit));
	// 边缘的大气
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	col = mix(col, to_lin(col_atm.rgb) * (0.55 + 0.6 * lit), f * 0.85);
	float g = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(g) * 0.7, lock * 0.6) * (1.0 - lock * 0.35);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
#endif
	ALBEDO = col;
}
