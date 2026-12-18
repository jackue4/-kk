// NY-01 曼哈顿的楼：一张材质画所有楼（UV2.x = 面的种类 × 32 + 样式 + 256 × DK 楼号，UV2.y = 楼高米；UV = 墙：沿墙米数, 离楼脚高度 / 顶：世界 x, z）。
// 颜色和窗格在 ny_style.gdshaderinc。两个变体：ny_bldg.gdshader（不能拆 / 还没打过的块，没有 discard）和 ny_bldg_dk.gdshader（#define DK_HIDE：
// 已经换成体素画的块、塌掉的部分丢掉，见 shaders/destruct_kit/dk_hide.gdshaderinc）。手机上带 discard 的材质贵一点，所以只给挨过打的 768 米楼块换上
render_mode cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"
#include "res://shaders/nyc/ny_style.gdshaderinc"
#ifdef DK_HIDE
#include "res://shaders/destruct_kit/dk_hide.gdshaderinc"
#endif

uniform bool srgb_in = true;

varying vec2 v_k;

void vertex() {
	float c = floor(UV2.x + 0.5);
	int bld = int(c) >> 8;
	v_k = vec2(c - float(bld * 256), UV2.y);
#ifdef DK_HIDE
	DK_HIDE_VERTEX(bld, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz)
#endif
}

void fragment() {
#ifdef DK_HIDE
	if (DK_HIDE_DISCARD) {
		discard;
	}
#endif
	float code = floor(v_k.x + 0.5);
	int kind = int(code / 32.0);
	int sty = int(code - float(kind) * 32.0);
	vec3 emit;
	vec3 col = ny_style_color(kind, sty, UV, v_k.y, emit);
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
