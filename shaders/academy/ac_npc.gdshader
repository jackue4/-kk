shader_type spatial;
// 学院学生 NPC（scripts/academy/ac_people.gd）：八个人一张贴图一份材质，明暗和学院的建筑同一套两档光。
render_mode cull_back;
#include "res://shaders/academy/ac_light.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 t = texture(tex, UV);
	if (t.a < 0.4) {
		discard;
	}
	ALBEDO = t.rgb;
	EMISSION = t.rgb * 0.14;        // 和主角皮肤一样带点底光：脸背光时不发灰
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
