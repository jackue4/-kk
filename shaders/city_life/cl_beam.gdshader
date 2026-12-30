// 涩谷城市生活（CL-01）· 夜里车灯照在路上的一片柔光：贴着路面的加色片，越往前越散越淡
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform float lum = 0.0;
uniform bool srgb_in = true;
void fragment() {
	float z = UV.y;                                  // 0 车头 → 1 最远
	float w = mix(0.30, 1.0, z);
	float x = abs(UV.x * 2.0 - 1.0);
	float s1 = (x - 0.42 * w) / (0.26 * w + 0.05);   // 别用 pow：底数是负的会出 NaN，泛光一糊就是一团白
	float s2 = x / (0.5 * w);
	float two = exp(-s1 * s1) + 0.5 * exp(-s2 * s2);
	float a = two * smoothstep(0.0, 0.10, z) * (1.0 - z) * (1.0 - z) * (1.0 - smoothstep(0.8, 1.0, x));
	ALBEDO = vec3(1.0, 0.86, 0.62) * a * lum * (srgb_in ? 0.42 : 0.50);
	HB_CAP_GLOW
}
