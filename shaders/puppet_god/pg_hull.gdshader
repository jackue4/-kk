// 墨线：反面外扩一圈，粗细按屏幕像素算、近处封顶。瓷偶（顶点色有材质码）和旧 Boss 傀儡（doll = 0）共用
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
#include "res://shaders/puppet_god/pg_near.gdshaderinc"
uniform vec3 ink : source_color = vec3(0.17, 0.07, 0.24);
uniform float px = 2.2;
uniform float max_w = 0.28;       // 最粗几米
uniform float unit = 1.0;         // 1 模型单位 = 几米
uniform float doll = 1.0;
uniform float t = 0.0;
uniform float wind = 1.0;
uniform vec3 lag = vec3(0.0);
uniform float fade_y0 = -1000.0;
uniform float burn = 0.0;
void vertex() {
	float k = 1.0;
	if (doll > 0.5) {
		float w = COLOR.b;
		if (w > 0.002) {
			float ph = VERTEX.x * 5.0 + VERTEX.z * 3.0;
			vec3 sw = vec3(sin(t * 1.7 + ph + VERTEX.y * 2.0), 0.35 * sin(t * 2.3 + ph), cos(t * 1.4 + ph * 0.8 + VERTEX.y * 2.4));
			VERTEX += (sw * 0.055 * wind + lag) * w;
		}
		float code = floor(COLOR.r * 8.0 + 0.5);
		if ((code > 1.5 && code < 2.5) || (code > 4.5 && code < 6.5)) {
			k = 0.0;
		}
	}
	float d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float pw = 2.0 * d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y) * px;
	VERTEX += normalize(NORMAL) * min(pw, max_w) * k / unit;
	if (VERTEX.y < fade_y0 || burn > 0.02) {
		VERTEX = vec3(0.0);
	}
}
void fragment() {
	if (pg_near(FRAGCOORD.xy, VERTEX, SCREEN_UV, VIEWPORT_SIZE)) {
		discard;
	}
	ALBEDO = ink;
}
