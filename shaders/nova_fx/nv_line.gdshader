// NovaFx 瞄准线（开口圆筒，半径 1、高 0~1，UV.y 沿线）：正中一根细亮线 + 一圈薄光，线上一格格短划往前跑、隔一段冲过去一粒亮点，
// 线头（长到哪）有一颗光点。fill：0 → 1 从起点长到终点；solid = 1：整条亮起来变粗（= 要打出来了）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float fill = 0.0;
uniform float solid = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float vrep = 10.0;      // 短划沿线重复几次（脚本按 长 ÷ 5 米 给）
uniform float fade = 0.0;

void fragment() {
	if (!FRONT_FACING) {
		discard;
	}
	float f = abs(dot(normalize(NORMAL), VIEW));
	float v = UV.y;
	float on = 1.0 - smoothstep(fill - 0.004, fill, v);
	on *= smoothstep(0.0, 0.01, v);
	// 细线：正中那一丝；要打了就粗一倍
	float thr = smoothstep(mix(0.93, 0.80, solid), mix(0.99, 0.95, solid), f);
	float dash = fract(v * vrep - t * 2.4 + seed);
	float dk = smoothstep(0.0, 0.06, dash) * (1.0 - smoothstep(0.58, 0.66, dash));
	float pulse = pow(fract(v * vrep * 0.2 - t * 1.6 + seed * 0.37), 9.0);
	float body = thr * on * mix(0.25 + 0.75 * dk, 1.0, solid);
	float heat = clamp(0.45 + pulse * 0.8 + solid * 0.6, 0.0, 1.0);
	vec3 col = mix(c_body.rgb, c_core.rgb, heat) * body;
	float a = body * 0.92;
	// 薄光 + 冲过去的亮点 + 线头
	float halo = pow(f, 2.2) * on;
	col += c_body.rgb * halo * (0.16 + 0.5 * solid + 0.7 * pulse);
	float head = exp(-nv_sq((v - fill) * vrep * 2.2)) * (1.0 - solid) * step(fill, 0.995);
	col += c_hot.rgb * head * pow(f, 1.3) * 1.6;
	float keep = 1.0 - fade;
	col *= gain * keep;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a * keep, 0.0, 1.0);
}
