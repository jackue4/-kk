// 涩谷夜里路灯照在地上的一团柔光（12-16，scripts/city/city_lamps.gd）：贴地的加色片，中间亮、往外慢慢淡没，没有边。
// 不是反射、也不是真的灯：一张 MultiMesh 一次画完，白天 lum = 0 时在顶点里收成一个点，不出像素（着色器在进图黑幕里就编好了）。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform float lum = 0.0;
uniform float far = 600.0;
uniform bool srgb_in = true;
uniform vec3 warm = vec3(1.0, 0.70, 0.38);
varying float v_k;
void vertex() {
	float d = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	v_k = lum * (1.0 - smoothstep(far * 0.7, far, d));
	VERTEX *= step(0.002, v_k);
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	p.xyz *= 1.0 - min(0.0035, 0.25 / max(d, 1.0));      // 往镜头挪一点点：远处不和地面打架
	POSITION = PROJECTION_MATRIX * p;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r2 = dot(q, q);
	float a = max(1.0 - r2, 0.0);
	a = a * a * (0.55 + 0.45 * a);
	ALBEDO = warm * a * v_k * (srgb_in ? 0.20 : 0.30);
	HB_CAP_GLOW
}
