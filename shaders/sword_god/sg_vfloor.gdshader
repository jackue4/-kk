// 虚空的水面
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/sword_god/sg_void_inc.gdshaderinc"
uniform vec4 who_a = vec4(0.0, 0.0, 0.0, 0.0);      // 主角 / Boss 脚下的一圈圈涟漪：xyz 位置、w 多强
uniform vec4 who_b = vec4(0.0, 0.0, 0.0, 0.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float rip(vec4 w) {
	float d = distance(wp.xz, w.xz);
	float u = fract(d * 0.42 - vt * 0.9);
	return smoothstep(0.16, 0.0, abs(u - 0.5)) * exp(-d * 0.55) * w.w * smoothstep(0.3, 0.9, d);
}
void fragment() {
	vec3 rd = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 c = void_floor(wp, rd, CAMERA_POSITION_WORLD);
	c += vd_mood(vec3(0.85, 0.66, 1.0)) * (rip(who_a) + rip(who_b)) * 0.55;
	ALBEDO = vd_out(c);
}
