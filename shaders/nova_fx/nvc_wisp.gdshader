// NovaComic 赛璐璐火（nvc.gd wisp / flame）：三四档平涂的火苗 —— 墨 / 深蓝描边、本色、亮、白芯，档线全是硬的。
// UV.y 1 = 根、0 = 梢，往梢上流。bill = 1：绕竖轴朝镜头立着（命中后身上 / 地上烧着的蓝火）；0 = 照节点自己的朝向（贴地的火丝）。
// k 0 → 1 寿命：越烧越细、最后断成几截。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float t = 0.0;
uniform float k = 0.0;
uniform float seed = 0.0;
uniform float cols = 1.0;       // 横向几簇
uniform float flow = 1.0;
uniform float bill = 0.0;
uniform float hot = 0.0;        // 白芯多少
uniform float opac = 1.0;
uniform float spindle = 0.0;    // 1 = 两头尖的一缕（贴地的火丝）；0 = 平根（立着烧的火）

void vertex() {
	vec3 wp;
	if (bill > 0.5) {
		vec3 c = MODEL_MATRIX[3].xyz;
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		vec3 to = INV_VIEW_MATRIX[3].xyz - c;
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to) + vec3(0.0001, 0.0, 0.0));
		wp = c + side * VERTEX.x * sx + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.5) * sy;
	} else {
		wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float u = UV.x;
	float v = 1.0 - UV.y;                  // 0 根 → 1 梢
	float tk = nc_tick(t);
	float warp = texture(nz_a, vec2(u * cols * 0.5 + seed * 2.0, v * 0.45 - tk * 0.5 * flow)).r - 0.5;
	vec2 nu = vec2(u * cols * 0.55 + seed + warp * 0.3, v * 0.42 - t * 0.9 * flow);
	float n = texture(nz_b, nu).g * 0.62 + texture(nz_b, nu * vec2(2.1, 1.6) + vec2(0.31, tk * 0.2)).g * 0.38;
	float side = 1.0 - abs(u * 2.0 - 1.0);
	float prof = (1.0 - v) * mix(0.55, 1.0, smoothstep(0.0, 0.5, side)) * mix(1.0, smoothstep(0.0, 0.3, v) * 1.5, spindle);
	float shape = prof * 0.95 + (n - 0.5) * mix(0.5, 1.5, v) + (side - 0.5) * 0.3;
	shape *= smoothstep(0.0, 0.12, side) * smoothstep(0.0, 0.06, v + 0.02);
	float th = mix(0.36, 1.05, k * k);
	float a = nc_cut(shape, th, 0.012);
	vec3 col = mix(c_ink.rgb, c_deep.rgb, 0.55);
	col = mix(col, c_body.rgb, nc_cut(shape, th + 0.07, 0.012));
	col = mix(col, c_light.rgb, nc_cut(shape, th + 0.27 - hot * 0.08, 0.012));
	col = mix(col, c_white.rgb, nc_cut(shape, th + 0.50 - hot * 0.2, 0.012));
	vec3 add = c_body.rgb * smoothstep(th - 0.25, th, shape) * 0.22 * (1.0 - k);
	a *= opac;
	ALBEDO = col * a + add * (1.0 - a) * opac;
	ALPHA = a;
}
