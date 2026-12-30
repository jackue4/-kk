shader_type spatial;
render_mode cull_back;

// PF-113c：塔和灯牌都是同一顶点布局的实体面。按材质统一选择，避免拆出第二份场景程序。
// 塔沿用原来的边缘光，灯牌不加。保持熔断材质和已拆楼灯牌的接口不变。
uniform bool neon_panel = false;
uniform bool srgb_in = true;
#define CEL_RIM (neon_panel ? 0.0 : 0.35)
#include "res://shaders/cel/cel_light.gdshaderinc"
#include "res://shaders/tokyo_tower/tt_tower.gdshaderinc"
#include "res://shaders/tokyo_tower/tt_neon.gdshaderinc"

void vertex() {
	if (neon_panel) {
		v_code = int(UV2.x + 0.5);
		v_asp = mod(UV2.y, 256.0);
		if (tb_on) {
			int tb_b = int(floor(UV2.y / 256.0)) - 1;
			if (tb_b >= 0 && tb_b < 4096 && texelFetch(tb_gone, ivec2(tb_b & 255, tb_b >> 8), 0).r > 0.5) {
				VERTEX = vec3(0.0, -1.0e6, 0.0);      // 整块牌子缩成一个点
			}
		}
	} else {
		v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		v_kind = UV2.x;
	}
}

void fragment() {
	vec3 col;
	vec3 emit;
	if (neon_panel) {
		tt_neon_color(UV, col, emit);
	} else {
		tt_tower_color(UV, col, emit);
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
