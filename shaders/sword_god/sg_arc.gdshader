// 葬神剑主的重刀光（扇环网格：UV.x 沿弧，UV.y 里 → 外）：照负责人 2026-12-17 给的参考 ——
// 一大弯厚实的紫：外沿一道鼓出来的白炽刃，往里是一笔一笔刷出来的亮丝压在深紫上，里缘烧成烟一样的丝，刀头最厚、尾巴拉成细尖。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/nova_fx/nv_inc.gdshaderinc"
uniform float head = 1.0;
uniform float tail = 1.0;
uniform float k = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float fat = 1.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float s = clamp((u - (head - tail)) / max(tail, 0.001), 0.0, 1.0);       // 0 尾 → 1 头
	float win = (1.0 - smoothstep(head - 0.015, head + 0.005, u)) * smoothstep(0.0, 0.10, s);
	float thick = pow(s, 0.7) * pow(sin(clamp(u * 0.94 + 0.03, 0.0, 1.0) * 3.14159), 0.35) * fat;
	float wv = texture(nz_a, vec2(u * 0.8 + seed, 0.3 + t * 0.1)).r - 0.5;
	float inner = 1.0 - thick * (0.96 + wv * 0.25);
	float w = (v - inner) / max(1.0 - inner, 0.001);
	// 一笔一笔的刷痕：沿弧拉得很长
	float b1 = texture(nz_b, vec2(u * 0.55 - t * 1.5 + seed, v * 1.1 + wv * 0.15)).r;
	float b2 = texture(nz_b, vec2(u * 1.1 - t * 2.4 + seed * 2.0, v * 2.4 + 0.3)).r;
	float b3 = texture(nz_a, vec2(u * 2.2 - t * 1.9, v * 1.8 + seed)).b;
	float br = b1 * 0.55 + b2 * 0.35 + b3 * 0.25;
	float er = k * 1.35 + (1.0 - win) * 1.6;
	float shape = w * 1.15 + 0.16 + (br - 0.5) * mix(1.1, 0.15, smoothstep(0.0, 0.7, w));
	float body = smoothstep(er, er + 0.10, shape) * step(0.0, w);
	float lip = smoothstep(0.74, 0.90, w) * (1.0 - smoothstep(0.975, 1.0, v));
	float lip2 = smoothstep(0.88, 0.95, w) * (1.0 - smoothstep(0.975, 1.0, v));
	vec3 col = mix(c_dark.rgb, c_deep.rgb, smoothstep(0.05, 0.45, w + br * 0.2));
	col = mix(col, c_body.rgb, smoothstep(0.40, 0.72, br * 0.62 + w * 0.45));
	float stroke = smoothstep(0.56, 0.74, br * 0.8 + w * 0.22);
	col += c_hot.rgb * stroke * (0.35 + 0.5 * w);
	col = mix(col, c_hot.rgb * 1.1, lip * (0.65 + 0.35 * b2));
	col = mix(col, c_core.rgb * 1.35, lip2 * smoothstep(0.1, 0.6, s));
	float rim = smoothstep(er, er + 0.04, shape) * (1.0 - smoothstep(er + 0.04, er + 0.2, shape));
	col += c_body.rgb * rim * 0.7;
	float a = body * mix(0.95, 0.5, (1.0 - w) * (1.0 - w)) * (1.0 - k * 0.35);
	col *= a;
	col += c_body.rgb * exp(-nv_sq((1.0 - v) / 0.035)) * win * (1.0 - k) * 0.5 * step(0.0, w);
	ALBEDO = nv_tone(col * gain);
	ALPHA = clamp(a, 0.0, 1.0);
}
