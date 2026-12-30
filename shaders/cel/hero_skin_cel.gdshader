// 三渲二测试（scripts/cel/cel_mode.gd）：主角 / 道友皮肤模型（shaders/hero_skin.gdshader）的三渲二版。
// cel_mode 开到 2 档以上时把这份代码换进 hero_skin.gdshader 的着色器资源，uniform 和原版一样（受击闪白 / 化光 / 黑皮的边缘光都照旧）。
// · 两段式明暗，交界处一窄条网点；受光侧一道硬边缘光（让人从背景里跳出来）
// · 不要自带的底光（floor_glow）：暗部由环境光那块浅蓝紫托住，再加底光就灰了
// · 粗糙度写描边记号：cel_ink 只给角色和怪描线
shader_type spatial;
stencil_mode write, compare_always, 37;      // PF-185：cel_ink_fast 靠它认角色

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float rough : hint_range(0.0, 1.0) = 0.8;
uniform float floor_glow : hint_range(0.0, 1.0) = 0.16;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glow_color : source_color = vec3(0.4, 0.7, 1.0);
uniform float rim : hint_range(0.0, 2.0) = 0.0;
uniform vec3 rim_color : source_color = vec3(0.55, 0.62, 0.78);

// 12-08 晚起角色的饱和 / 提亮 / 边缘光是全局参数（F9 调参面板，scripts/cel/cel_tune.gd），主角、道友、方块人、怪共用一套
global uniform float cel_char_sat;
global uniform float cel_char_brighten;
global uniform float cel_rim;
#define CEL_CUT 0.0
// CEL_SOFT：12-08 第一轮 0.16，这个模型交界处的网点散成一片噪点，收窄成几乎硬切
#define CEL_SOFT 0.04
#define CEL_RIM cel_rim
#define CEL_CAST 0.0
#include "res://shaders/cel/cel_light.gdshaderinc"

const float BAYER[16] = float[](0.03, 0.53, 0.16, 0.66, 0.78, 0.28, 0.91, 0.41, 0.22, 0.72, 0.09, 0.59, 0.97, 0.47, 0.84, 0.34);

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < 0.98) {
		ivec2 cell = ivec2(FRAGCOORD.xy) & ivec2(3);
		if (tex.a < BAYER[cell.y * 4 + cell.x]) {
			discard;
		}
	}
	vec3 base = cel_pop(tex.rgb, cel_char_brighten, cel_char_sat);
	ALBEDO = mix(base, vec3(1.0), flash * 0.6);
	ALBEDO = mix(ALBEDO, mix(glow_color, vec3(1.0), 0.35), glow * 0.85);
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	EMISSION = vec3(1.0, 0.95, 0.9) * flash * 0.25 + glow_color * glow * 1.6 + rim_color * step(0.5, edge) * rim * 0.6 * (1.0 - glow);
	ROUGHNESS = CEL_INK_MARK;
	SPECULAR = 0.0;
	METALLIC = 0.0;
}
