shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
// 说明见 v3_sub.gdshaderinc（两遍：不透明裁切写深度 + 半透明抹软边）
#include "res://_tasks/inherit/card_art/v3_sub.gdshaderinc"
void fragment() {
	vec4 c = subject_color(UV, VERTEX);
	ALBEDO = to_out(c.rgb);
	ALPHA = c.a * alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
