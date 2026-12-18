shader_type spatial;
// 大厅的招牌（图集 assets/academy/signs.webp.bin）：不吃光、正反面各自画、夜里亮一截交给辉光。
render_mode unshaded, cull_back, depth_prepass_alpha, shadows_disabled;

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform vec3 day_tint = vec3(1.0);

vec3 C(vec3 s) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return s;
#else
	return pow(max(s, vec3(0.0)), vec3(2.2));
#endif
}

void fragment() {
	vec4 t = texture(atlas, UV);
	// UV2.x：1 = 发光的招牌（霓虹 / 大屏），0 = 布幅 / 匾（夜里跟着环境暗一点）
	vec3 c = t.rgb;
	float lum = dot(c, vec3(0.3, 0.6, 0.1));
	vec3 lit = C(c) * (1.0 + 0.55 * night * smoothstep(0.35, 0.8, lum));
	vec3 cloth = C(c * day_tint);
	ALBEDO = mix(cloth, lit, UV2.x);
	ALPHA = t.a;
}
