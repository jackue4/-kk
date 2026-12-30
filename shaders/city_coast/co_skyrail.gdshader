// 天空光轨（CO-01）：两道细轨 + 一格格枕光；平时很淡，列车前后一段亮起来
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform vec3 t0 = vec3(0.0);
uniform vec3 t1 = vec3(0.0);
uniform vec3 t2 = vec3(0.0);
uniform vec3 col = vec3(0.86, 0.97, 1.0);
uniform vec3 col2 = vec3(1.0, 0.80, 0.90);
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = min(distance(w, t0), min(distance(w, t1), distance(w, t2)));
	float k = 1.0 - smoothstep(45.0, 130.0, d);
	float ax = max(fwidth(UV.x), 0.001);
	float ay = max(fwidth(UV.y), 0.001);
	float r = abs(abs(UV.x) - 0.72);
	float rail = clamp((0.075 - r) / ax + 0.5, 0.0, 1.0) * min(1.0, 0.15 / ax);
	float q = abs(fract(UV.y / 1.6) - 0.5) * 1.6;
	float tie = clamp((0.12 - q) / ay + 0.5, 0.0, 1.0) * min(1.0, 0.24 / ay) * step(abs(UV.x), 1.15);
	float far = 1.0 - smoothstep(500.0, 1500.0, distance(w, CAMERA_POSITION_WORLD));
	ALBEDO = mix(col, col2, 0.5 + 0.5 * sin(UV.y * 0.03));
	ALPHA = clamp(rail * mix(0.30 * far, 0.95, k) + tie * k * 0.55, 0.0, 1.0);
	HB_CAP_GLOW
}
