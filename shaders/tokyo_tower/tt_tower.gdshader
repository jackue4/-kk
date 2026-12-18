shader_type spatial;
// TT-01 东京铁塔（夜）：程序化格构塔（_tasks/tokyo_tower/bake.py 的 build_tower）。UV2.x = 种类：
// 0 格构杆件（颜色按离塔脚的高度分红 / 白色带）、1 展望台外墙、2 展望台玻璃（亮）、3 展望台顶 / 底、4 红色航空障碍灯、5 天线（红白小段）
// 夜里像被泛光灯从下往上打亮（参考图：深红铁塔、发光的结构线）：杆件自发光 = 本色 × (底亮 + 朝下 / 朝外的面更亮)，再加硬边的受光边
render_mode cull_back;
#define CEL_RIM 0.35
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform bool srgb_in = true;
uniform float base_y = 18.0;          // 塔脚地面海拔
uniform vec3 red_c = vec3(0.86, 0.13, 0.11);
uniform vec3 white_c = vec3(0.94, 0.90, 0.96);
uniform vec3 glow_c = vec3(1.0, 0.30, 0.16);
uniform float glow_k = 1.0;
uniform float deck_k = 1.0;

varying vec3 v_wp;
varying vec3 v_wn;
varying float v_kind;

// 白色带（离塔脚米数）：公开照片目测，近似
float white_band(float y) {
	float w = 0.0;
	w += step(94.0, y) * step(y, 106.0);
	w += step(166.0, y) * step(y, 176.0);
	w += step(202.0, y) * step(y, 212.0);
	w += step(228.0, y) * step(y, 238.0);
	w += step(262.0, y) * step(y, 270.0);
	w += step(280.0, y) * step(y, 287.0);
	return clamp(w, 0.0, 1.0);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_kind = UV2.x;
}

void fragment() {
	int kind = int(v_kind + 0.5);
	float y = v_wp.y - base_y;
	vec3 col = red_c;
	vec3 emit = vec3(0.0);
	if (kind == 0) {
		float wb = white_band(y);
		col = mix(red_c, white_c, wb);
		// 泛光：底下最亮，往上慢慢收；朝下 / 朝外的面多吃一点
		float up = clamp(1.0 - y / 420.0, 0.35, 1.0);
		float dn = clamp(-v_wn.y * 0.8 + 0.55, 0.3, 1.0);
		vec3 gc = mix(glow_c, vec3(1.0, 0.80, 0.86), wb * 0.7);
		emit = gc * (0.55 * up + 0.35 * dn * up) * glow_k;
		// 节点处一点白芯（每层横梁附近更亮）：发光 = 实心色块 + 白芯
		emit += vec3(1.0, 0.75, 0.6) * step(0.86, fract(y / 9.0)) * 0.18 * glow_k;
	} else if (kind == 1) {
		col = vec3(0.80, 0.80, 0.88);
		emit = vec3(0.35, 0.28, 0.42) * 0.4;
	} else if (kind == 2) {
		// 展望台的玻璃：亮着的冷白，竖梃 2 米一道，玻璃下沿一条更亮
		float mul = step(0.9, fract(UV.x / 2.0));
		vec3 gl = vec3(0.78, 0.94, 1.0);
		col = mix(gl, vec3(0.5, 0.5, 0.6), mul);
		emit = gl * (1.0 - mul) * 1.35 * deck_k;
		emit += vec3(1.0, 0.70, 0.90) * (1.0 - mul) * step(fract(UV.y), 0.08) * 0.4;
	} else if (kind == 3) {
		col = vec3(0.46, 0.44, 0.54);
	} else if (kind == 4) {
		col = vec3(1.0, 0.15, 0.12);
		// 航空障碍灯：小红块（贴近时别冲出一大团辉光）
		emit = vec3(1.0, 0.20, 0.16) * 1.5;
	} else {
		float seg = step(0.5, fract(y / 6.0));
		col = mix(red_c, white_c, seg);
		emit = col * 0.45 * glow_k;
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
