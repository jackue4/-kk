// NovaFx 弧光（扇环网格：UV.x 沿弧 0 → 1，UV.y 径向 0 里 → 1 外；爪痕 / 尾扫 / 翼斩共用）。
// 一弯月牙：外缘是一道锋利的白刃，往里 亮 → 本色 → 深，里缘被沿弧高速流动的条纹撕成一缕缕拖出去的丝；
// 两头收尖。head：刀头扫到弧的哪了（0 → 1，可以超过 1）；tail：刀头后面留多长（占弧长）；k：0 → 1 烧没（从里缘、从丝的缝里）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float head = 1.0;
uniform float tail = 1.0;
uniform float k = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float urep = 2.0;       // 条纹沿弧重复几次

void fragment() {
	float u = UV.x;
	float v = UV.y;
	// 刀头 / 拖尾窗口
	float lead = 1.0 - smoothstep(head - 0.02, head, u);
	float back = smoothstep(head - tail, head - tail * 0.35, u);
	float win = lead * back;
	// 月牙厚度：中间厚两头尖；刀头那一端更厚
	float s = clamp((u - (head - tail)) / max(tail, 0.001), 0.0, 1.0);        // 0 尾 → 1 头
	float thick = pow(sin(clamp(u, 0.0, 1.0) * 3.14159), 0.55) * mix(0.35, 1.0, s);
	float inner = 1.0 - thick * 0.92;                                           // 里缘在哪
	float w = (v - inner) / max(1.0 - inner, 0.001);                            // 0 里缘 → 1 外缘
	float n1 = texture(nz_b, vec2(u * urep - t * 2.6 + seed, v * 1.6)).r;
	float n2 = texture(nz_b, vec2(u * urep * 0.5 - t * 1.4 + seed * 2.0, v * 2.6 + 0.3)).r;
	float n = n1 * 0.65 + n2 * 0.5;
	// 里缘侵蚀：越靠里越靠条纹撑着
	float shape = w * 1.25 + 0.12 + (n - 0.5) * mix(0.95, 0.12, smoothstep(0.0, 0.8, w));
	float th = mix(0.02, 1.25, k) + (1.0 - win) * 1.6;
	float body = smoothstep(th, th + 0.06, shape) * step(0.0, w);
	float blade = smoothstep(0.86, 0.95, w) * (1.0 - smoothstep(0.985, 1.0, v));
	float x = 0.26 + (shape - th) * 0.5 + blade * 0.6 + n * 0.14 - k * 0.25;
	vec3 col = nv_ramp(x);
	float rim = smoothstep(th, th + 0.03, shape) * (1.0 - smoothstep(th + 0.03, th + 0.14, shape));
	col += c_hot.rgb * rim * 0.45 * (1.0 - k);
	float a = body * mix(0.96, 0.75, k);
	col *= a;
	// 外缘外面一线光
	col += c_body.rgb * exp(-nv_sq((1.0 - v) / 0.05)) * win * (1.0 - k) * 0.35 * step(0.0, w);
	col *= gain;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a, 0.0, 1.0);
}
