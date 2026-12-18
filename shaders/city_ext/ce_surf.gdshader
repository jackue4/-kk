// 涩谷外圈分区的表面材质（CE-01 第二版）：一张贴图数组（石板 / 砖 / 瓷砖 / 瓦 / 窗 / 橱窗…，_tasks/city_ext/bake_tex.py 烘）+ 一张招牌图集，
// 光照用全项目共用的两段式三渲二。分区里所有东西共用这一个着色器，材质只差 glow（白天 0.1 上下、夜里 1 上下）。没有逐像素噪声。
// 顶点：COLOR.rgb = 染色，COLOR.a < 1 = 自发光份额；UV = 贴图坐标；UV2.x = 层号（0~19 表面，100 = 招牌图集，-1 = 纯色）
shader_type spatial;
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D signs : filter_linear_mipmap_anisotropic;
uniform bool srgb_in = true;
uniform float glow = 1.0;
uniform float alb = 1.0;       // 兼容渲染器没有高光余量，白天浅色石板会顶到纯白：那一档压到 0.84
varying flat float v_l;
void vertex() {
	v_l = UV2.x;
}
void fragment() {
	vec3 c = COLOR.rgb;
	if (v_l > 99.0) {
		c *= texture(signs, UV).rgb;
	} else if (v_l > -0.5) {
		c *= texture(surf, vec3(UV, floor(v_l + 0.5))).rgb;
	}
	c = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	float e = (1.0 - COLOR.a) * glow;
	ALBEDO = c * alb * (1.0 - min(e, 1.0) * 0.6);
	EMISSION = c * e;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
