shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// 学院立体卡 · 飘在卡前的花瓣 / 叶子；离镜头近的虚一点
#include "res://shaders/card3d_inc.gdshaderinc"
uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform float blur = 0.0;
void fragment() {
	vec4 c = textureLod(tex, UV, blur);
	ALBEDO = to_out(card_finish(c.rgb * (FRONT_FACING ? 1.0 : 0.86)));
	ALPHA = c.a * alpha;
}
