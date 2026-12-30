shader_type spatial;
// TT-01 东京铁塔（夜）：程序化格构塔（_tasks/tokyo_tower/bake.py 的 build_tower）。UV2.x = 种类：
// 0 格构杆件（颜色按离塔脚的高度分红 / 白色带）、1 展望台外墙、2 展望台玻璃（亮）、3 展望台顶 / 底、4 红色航空障碍灯、5 天线（红白小段）
// 夜里像被泛光灯从下往上打亮（参考图：深红铁塔、发光的结构线）：杆件自发光 = 本色 × (底亮 + 朝下 / 朝外的面更亮)，再加硬边的受光边
render_mode cull_back;
#define CEL_RIM 0.35
#include "res://shaders/cel/cel_light.gdshaderinc"

// PF-113c：只在分开编译的同包对照使用，保留原布局和受光参数。
uniform bool srgb_in = true;
#include "res://shaders/tokyo_tower/tt_tower.gdshaderinc"

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_kind = UV2.x;
}

void fragment() {
	vec3 col;
	vec3 emit;
	tt_tower_color(UV, col, emit);
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
