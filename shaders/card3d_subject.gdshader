shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
// 立体卡 · 灵丹本体（不透明 + 裁切，写深度）。说明见 card3d_subject.gdshaderinc。

#include "res://shaders/card3d_subject.gdshaderinc"

void fragment() {
	vec4 c = subject_color(UV, VERTEX);
	ALBEDO = to_out(c.rgb);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
