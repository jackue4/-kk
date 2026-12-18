// 撕着地面冲出去的剑气（参考图三）：一条竖着的带子，UV.x 0 起点 → 1 尽头，UV.y 0 地面 → 1 顶。
// 根上白炽的一条，往上是往前倒的火舌，越靠前越高；reach 冲到哪了，k 烧没
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/nova_fx/nv_inc.gdshaderinc"
uniform float reach = 0.0;
uniform float k = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float len = 30.0;
void fragment() {
	float x = UV.x;
	float y = UV.y;
	float bk = reach - x;                                     // 剑锋过去多远
	if (bk < -0.004) { discard; }
	float m = x * len;
	float age = clamp(bk * 1.1 + k, 0.0, 1.0);
	float a1 = texture(nz_b, vec2(m * 0.050 - y * 0.30 - t * 0.9 + seed, y * 0.55 - t * 0.5)).r;
	float a2 = texture(nz_b, vec2(m * 0.13 - y * 0.7 - t * 1.8, y * 1.1 - t * 1.1 + seed)).g;
	float a3 = texture(nz_a, vec2(m * 0.021 + seed * 3.0, 0.4)).r;
	float front = exp(-bk * len * 0.16);
	float h = mix(0.20 + 0.42 * a3, 1.0, front) * (1.0 - 0.55 * age);      // 这里该有多高
	float f = 1.0 - y / max(h, 0.02);
	float shape = f + (a1 * 0.65 + a2 * 0.5 - 0.58) * 1.15 - k * 1.35 - age * 0.28;
	float body = smoothstep(0.05, 0.20, shape);
	float heat = clamp(shape * 0.50 + front * 0.16 - k * 0.5, 0.0, 1.0);
	// 往前斜着拉的亮丝：压在深色上，不糊成一片白
	float s1 = texture(nz_b, vec2(m * 0.030 - y * 1.10 - t * 1.3, y * 0.42 + m * 0.018 + seed)).r;
	float silk = smoothstep(0.55, 0.78, s1) * (1.0 - y * 0.5);
	vec3 c = nv_ramp(0.04 + heat * 0.34) + c_hot.rgb * silk * 0.80 * smoothstep(0.1, 0.4, shape);
	float rim = smoothstep(0.05, 0.12, shape) * (1.0 - smoothstep(0.12, 0.28, shape));
	c = mix(c * c, c, 0.40) * 1.1;                                         // 压深：不然一片发白
	c += c_hot.rgb * rim * 0.55 + c_body.rgb * rim * 0.4;
	float root = exp(-y * 16.0) * (1.0 - k);
	float a = clamp(body * mix(0.9, 0.55, y) + root * 0.8, 0.0, 1.0);
	c = c * body + c_core.rgb * root * 0.7;
	float ends = smoothstep(0.0, 0.03, x) * mix(0.10, 1.0, smoothstep(2.0, 10.0, -VERTEX.z));      // 从镜头边上擦过去时淡一点，不糊脸
	ALBEDO = nv_tone(c * gain) * ends;
	ALPHA = a * ends;
}
