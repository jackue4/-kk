// 涩谷城市生活（CL-01）· 红绿灯的灯芯：盖在原来画死的灯上，亮哪颗由时钟定（cl_cars.gd 每帧灌 state）。
// COLOR.r × 8 = 第几颗：0 绿 1 黄 2 红（车灯，横排）、3 红 4 绿（人行灯）、7 = 灯框。state：x y = 外城 南北 / 东西，z w = 十字路口 南北 / 东西；0 绿 1 黄 2 红 3 红（全向人行）
shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform vec4 state = vec4(0.0);
uniform bool srgb_in = true;
varying flat vec4 v_c;
void vertex() {
	float i = floor(COLOR.r * 8.0 + 0.5);
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 f = normalize(MODEL_MATRIX[2].xyz);
	bool ns = abs(f.z) > abs(f.x);      // 灯面朝南北 = 管南北向的车
	bool core = length(o.xz) < 62.0;
	float s = core ? (ns ? state.z : state.w) : (ns ? state.x : state.y);
	float other = core ? (ns ? state.w : state.z) : (ns ? state.y : state.x);
	vec3 c = vec3(0.09, 0.10, 0.12);
	float on = 0.0;
	if (i < 0.5) { on = step(s, 0.5); c = mix(vec3(0.07, 0.20, 0.17), vec3(0.20, 0.98, 0.70), on); }
	else if (i < 1.5) { on = step(abs(s - 1.0), 0.4); c = mix(vec3(0.24, 0.19, 0.07), vec3(1.0, 0.78, 0.20), on); }
	else if (i < 2.5) { on = step(1.5, s); c = mix(vec3(0.26, 0.08, 0.08), vec3(1.0, 0.25, 0.22), on); }
	else if (i < 4.5) {
		float walk = (s < 0.5 || (s > 2.5 && other > 2.5)) ? 1.0 : 0.0;
		on = i < 3.5 ? 1.0 - walk : walk;
		c = i < 3.5 ? mix(vec3(0.26, 0.08, 0.08), vec3(1.0, 0.28, 0.24), on) : mix(vec3(0.07, 0.20, 0.17), vec3(0.22, 0.95, 0.72), on);
	}
	v_c = vec4(c, on);
}
void fragment() {
	vec3 c = srgb_in ? pow(v_c.rgb, vec3(2.2)) : v_c.rgb;
	ALBEDO = c * (1.0 + v_c.a * 0.35);
	HB_CAP_GLOW
}
