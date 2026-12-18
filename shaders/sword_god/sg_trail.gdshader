// 刀光带：UV.x 0 = 刀头（新）→ 1 = 尾巴（旧），UV.y 0 = 靠柄 → 1 = 剑尖。
// 外缘一道白刃，往里烧成一缕缕丝；不是一整片色块。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float t = 0.0;
uniform float power = 1.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float n1 = texture(nz_b, vec2(u * 0.9 + t * 1.7, v * 1.3)).r;
	float n2 = texture(nz_b, vec2(u * 0.5 + t * 0.9, v * 2.7 + 0.37)).r;
	float n = n1 * 0.62 + n2 * 0.5;
	float age = smoothstep(0.0, 1.0, u);
	float w = (v - age * 0.55) / max(1.0 - age * 0.55, 0.01);      // 里缘随时间往外收
	float shape = w * 1.15 + 0.10 + (n - 0.5) * mix(1.3, 0.42, smoothstep(0.1, 0.85, w));
	float th = mix(0.44, 1.15, age * age) ;
	float body = smoothstep(th, th + 0.07, shape) * step(0.0, w);
	float blade = smoothstep(0.82, 0.95, v) * (1.0 - smoothstep(0.985, 1.0, v));
	float x = 0.24 + (shape - th) * 0.42 + blade * 0.65 + n * 0.12 - age * 0.30;
	vec3 col = nv_ramp(x);
	body *= 1.0 - smoothstep(0.80, 1.0, u);
	float a = body * mix(0.92, 0.5, age) * COLOR.a;
	col *= a;
	col += c_body.rgb * exp(-nv_sq((1.0 - v) / 0.05)) * (1.0 - age) * 0.35 * COLOR.a;
	col *= gain * power;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a * power, 0.0, 1.0);
}
