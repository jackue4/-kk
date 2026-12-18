shader_type spatial;
// 大厅两块 LED 大屏（2026-12-11）：SubViewport 画好的一张图，自己发光、不吃明暗；屏上一道很慢的亮带 + 极淡的横纹（远了淡掉，不闪）。
render_mode unshaded, cull_back, fog_disabled;

uniform sampler2D pic : filter_linear_mipmap, repeat_disable;
uniform float night : hint_range(0.0, 1.0) = 0.0;

vec3 C(vec3 s) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return s;
#else
	return pow(max(s, vec3(0.0)), vec3(2.2));
#endif
}

void fragment() {
	vec3 c = texture(pic, UV).rgb;
	float y = UV.y * 150.0;
	float fw = fwidth(y);
	float ln = smoothstep(0.32, 0.5, abs(fract(y) - 0.5)) * (1.0 - smoothstep(0.15, 0.45, fw));
	c *= 1.0 - 0.07 * ln;
	ALBEDO = C(c) * (1.0 + 0.10 * night);
}
