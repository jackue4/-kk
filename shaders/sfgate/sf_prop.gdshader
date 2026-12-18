shader_type spatial;
// SF-02 战损大桥的模型道具（2026-12-14）：从 miniw_assets 烘出来的静态模型，所有贴图在一张图集里（content/map_sfgate/data/props_atlas.bin），
// 整座桥的模型道具合并成每块两三张网格、共用这一份材质。光照走游戏里三渲二共用的那套（亮 / 不亮两档）。
// 顶点色：rgb 乘到贴图上（烧毁 = 压黑、换色）；a = 保留多少饱和度（1 原色，0 全灰；烧毁的残骸给 0.25 左右）。
// 颜色约定同 city_cel：贴图按屏幕色（sRGB 原值）采，Forward+ 里转线性；兼容渲染器（网页）把 ALBEDO 当 sRGB，不转。
render_mode cull_disabled;

#include "res://shaders/cel/cel_light.gdshaderinc"
// DK-04：UV2.y = 道具号，打碎的整件顶点收掉（scripts/destruct_kit/dk_break.gd；dkb_on 默认关）
#include "res://shaders/destruct_kit/dk_break.gdshaderinc"

void vertex() {
	DKB_VERTEX(UV2.y)
}

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform bool srgb_in = true;

void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) {
		discard;
	}
	vec3 c = t.rgb;
	float g = dot(c, vec3(0.30, 0.52, 0.18));
	c = mix(vec3(g), c, COLOR.a) * COLOR.rgb;
	ALBEDO = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
