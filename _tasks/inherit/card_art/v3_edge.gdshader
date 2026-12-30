shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
// 学院立体卡 · 侧边：白 / 本阶色 / 白三道，像一张厚卡纸夹着一层彩芯
#include "res://shaders/card3d_inc.gdshaderinc"
uniform vec3 core_col = vec3(0.2, 0.4, 1.0);
uniform vec3 face_col = vec3(1.0);
void fragment() {
	float s = abs(UV.y - 0.5);
	vec3 c = mix(core_col, face_col, smoothstep(0.2, 0.24, s));
	float nl = dot(normalize(NORMAL), key_dir()) * 0.5 + 0.5;
	ALBEDO = to_out(card_finish(c * (0.62 + 0.36 * nl)));
}
