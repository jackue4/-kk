// 涩谷城市生活（CL-02）· 轮胎烟的小团：朝着镜头的一小团云，两块明暗、边上被噪声啃掉，越散越薄
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform bool srgb_in = true;
varying vec2 v_k;
void vertex() {
	v_k = INSTANCE_CUSTOM.xy;                        // 散了几成、随机数
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = atan(q.y, q.x);
	float r = length(q);
	float e = 0.74 + 0.10 * sin(a * 5.0 + v_k.y * 3.0) + 0.07 * sin(a * 3.0 - v_k.y * 5.0);
	float m = 1.0 - smoothstep(e - 0.30 - 0.3 * v_k.x, e, r);
	float lit = smoothstep(-0.25, 0.15, -q.y * 0.8 - q.x * 0.4 + 0.15);
	vec3 c = mix(vec3(0.80, 0.84, 0.93), vec3(0.98, 0.98, 1.0), lit);
	ALBEDO = srgb_in ? pow(c, vec3(2.2)) : c;
	ALPHA = m * (1.0 - v_k.x) * 0.55;
	HB_CAP_GLOW
}
