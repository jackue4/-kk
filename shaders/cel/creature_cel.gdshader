// 三渲二测试（scripts/cel/cel_mode.gd）：怪 / 生物模型（creature_model.gd 读进来的 glb，原来是 StandardMaterial3D）换上的三渲二材质。
// cel_mode 按原材质一份一份转（同一张贴图的共用一份），用表面覆盖材质挂上，关掉时摘掉。
// 像素贴图：最近点采样（和原版一样，不糊）。双面画，背面翻法线。粗糙度写描边记号。
shader_type spatial;
render_mode cull_disabled;
stencil_mode write, compare_always, 37;      // PF-185：cel_ink_fast 靠它认角色

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform bool use_vcol = false;
uniform float alpha_cut = 0.0;

// 12-08 晚起角色的饱和 / 提亮 / 边缘光是全局参数（F9 调参面板，scripts/cel/cel_tune.gd），主角、道友、方块人、怪共用一套
global uniform float cel_char_sat;
global uniform float cel_char_brighten;
global uniform float cel_rim;
#define CEL_CUT 0.0
#define CEL_SOFT 0.04
#define CEL_RIM cel_rim
#define CEL_CAST 0.0
#include "res://shaders/cel/cel_light.gdshaderinc"

void fragment() {
	vec4 t = texture(albedo_tex, UV) * albedo;
	if (use_vcol) {
		t.rgb *= COLOR.rgb;
	}
	if (t.a < alpha_cut) {
		discard;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = cel_pop(t.rgb, cel_char_brighten + 0.03, cel_char_sat + 0.03);      // 怪的贴图比主角的暗一点：多提一点
	ROUGHNESS = CEL_INK_MARK;
	SPECULAR = 0.0;
	METALLIC = 0.0;
}
