// 三渲二测试（scripts/cel/cel_mode.gd）：方块人（shaders/block.gdshader，voxel_hero.gd）的三渲二版，和 hero_skin_cel 同一套做法。
// uniform 和原版一样；方块面是平的，交界直接硬切
shader_type spatial;
stencil_mode write, compare_always, 37;      // PF-185：cel_ink_fast 靠它认角色

uniform float rough : hint_range(0.0, 1.0) = 0.55;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glow_color : source_color = vec3(0.4, 0.7, 1.0);

// 12-08 晚起角色的饱和 / 提亮 / 边缘光是全局参数（F9 调参面板，scripts/cel/cel_tune.gd），主角、道友、方块人、怪共用一套
global uniform float cel_char_sat;
global uniform float cel_char_brighten;
global uniform float cel_rim;
#define CEL_CUT 0.0
#define CEL_SOFT 0.0
#define CEL_RIM (cel_rim * 0.875)
#define CEL_CAST 0.0
#include "res://shaders/cel/cel_light.gdshaderinc"

void fragment() {
	ALBEDO = mix(cel_pop(COLOR.rgb, cel_char_brighten - 0.02, cel_char_sat - 0.02), vec3(1.0), flash * 0.6);
	ALBEDO = mix(ALBEDO, mix(glow_color, vec3(1.0), 0.35), glow * 0.85);
	EMISSION = vec3(1.0, 0.95, 0.9) * flash * 0.25 + glow_color * glow * 1.6;
	ROUGHNESS = CEL_INK_MARK;
	SPECULAR = 0.0;
	METALLIC = 0.0;
}
