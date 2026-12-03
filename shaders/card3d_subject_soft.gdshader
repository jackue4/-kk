shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 立体卡 · 灵丹本体的软边（半透明、不写深度：盖在裁切那一遍上面，把锯齿边抹软）。说明见 card3d_subject.gdshaderinc。

#include "res://shaders/card3d_subject.gdshaderinc"

void fragment() {
	vec4 c = subject_color(UV, VERTEX);
	ALBEDO = to_out(c.rgb);
	ALPHA = c.a * alpha;
}
