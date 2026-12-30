// 涩谷城市生活（CL-02）· 尾灯拖出来的细光：中间亮两边淡，越往后越细
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform bool srgb_in = true;
varying float v_k;
void vertex() {
	v_k = INSTANCE_CUSTOM.x;
	VERTEX.x *= mix(1.0, 0.15, -VERTEX.z);
}
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float z = UV.y;                                  // 1 = 车尾
	float a = (1.0 - x * x) * z * z * v_k;
	vec3 c = mix(vec3(1.0, 0.16, 0.22), vec3(1.0, 0.62, 0.50), (1.0 - x) * z);
	ALBEDO = c * a * (srgb_in ? 0.9 : 0.75);
	HB_CAP_GLOW
}
