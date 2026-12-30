// 涩谷城市生活（CL-01）· 行人头顶的小气泡：永远朝镜头的小牌子，一次画完。INSTANCE_CUSTOM = (第几格, 放大几成, 透明度, 0)
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform sampler2D atlas : filter_linear;
uniform bool srgb_in = true;
uniform float lum = 1.0;
varying vec2 v_uv;
varying float v_a;
void vertex() {
	float i = floor(INSTANCE_CUSTOM.x + 0.5);
	v_uv = (vec2(mod(i, 4.0), floor(i / 4.0)) + UV) / vec2(4.0, 9.0);
	v_a = INSTANCE_CUSTOM.z;
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	// 远了不要小到看不清，近了不要糊脸
	float k = clamp(-c.z / 9.0, 0.75, 1.5) * INSTANCE_CUSTOM.y;
	c.xy += VERTEX.xy * k;
	POSITION = PROJECTION_MATRIX * c;
}
void fragment() {
	vec4 t = texture(atlas, v_uv);
	vec3 c = srgb_in ? pow(t.rgb, vec3(2.2)) : t.rgb;
	ALBEDO = c * lum;
	ALPHA = t.a * v_a;
	HB_CAP_GLOW
}
