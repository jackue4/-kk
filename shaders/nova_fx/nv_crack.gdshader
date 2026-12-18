// NovaFx 熔岩地裂（贴地长条，UV.x 沿裂缝 0 → 1、UV.y 横向）：一道从起点撕出去的地缝。
// 主缝是一条蜿蜒的、粗细不匀的口子：里面是流动的熔岩（白芯 → 亮 → 本色），两沿是焦黑的翻边；
// 主缝两侧爬出去细的支缝（裂纹噪声，离主缝越远越少），缝外一层热光；缝头（reach 处）一团白热。
// len / wid = 这条的长宽（米），纹理按米铺。reach 0 → 1 裂到哪了；heat 1 熔融 → 0 冷成一道焦痕。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float reach = 1.0;
uniform float heat = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float len = 40.0;
uniform float wid = 5.0;

void fragment() {
	float x = UV.x;
	float y = (UV.y * 2.0 - 1.0);
	vec2 m = vec2(x * len, y * wid * 0.5);                   // 米
	// 中线蜿蜒
	float c1 = texture(nz_a, vec2(m.x * 0.021 + seed, seed * 0.37)).r - 0.5;
	float c2 = texture(nz_a, vec2(m.x * 0.09 + seed * 2.0, 0.63)).a - 0.5;
	float cy = c1 * 0.6 + c2 * 0.2;
	float d = abs(y - cy);                                   // 0~1（半宽 = 1）
	// 主缝半宽：粗细不匀，两头收尖
	float wn = texture(nz_a, vec2(m.x * 0.05 + seed * 3.0, 0.21)).r;
	float open = smoothstep(reach + 0.001, reach - 0.10, x) * smoothstep(0.0, 0.04, x);
	float wmain = (0.20 + 0.24 * wn) * open;
	float main = (1.0 - smoothstep(wmain * 0.55, wmain, d)) * step(0.0005, wmain);
	float crust = (1.0 - smoothstep(wmain, wmain * 1.7 + 0.08, d)) * open * (1.0 - main);
	// 支缝
	float cr = texture(nz_b, m * 0.045 + vec2(seed, seed * 1.3)).b;
	float near = 1.0 - smoothstep(0.15, 0.98, d);
	float branch = smoothstep(0.26, 0.7, cr) * near * open * (1.0 - main);
	// 熔岩流动
	float lava = texture(nz_b, vec2(m.x * 0.03 - t * 0.5 + seed, y * 0.6 + 0.2)).r;
	float cell = texture(nz_a, m * 0.11 + vec2(-t * 0.2, 0.0)).g;
	float tip = exp(-nv_sq((x - reach) * len / max(wid * 0.9, 1.0))) * exp(-d * d * 7.0) * step(reach, 0.995) * step(0.01, reach);
	float flick = 0.85 + 0.15 * sin(t * 13.0 + m.x * 0.4);
	float hx = heat * flick;
	vec3 col = vec3(0.0);
	float a = 0.0;
	// 焦黑翻边
	a = crust * 0.82;
	col = c_dark.rgb * 0.5 * a;
	// 主缝
	float temp = 0.24 + hx * (0.26 + lava * 0.34 + cell * 0.16) - (d / max(wmain, 0.001)) * 0.3;
	temp += exp(-nv_sq(d / max(wmain * 0.16, 0.004))) * 0.3 * hx;
	col = mix(col, nv_ramp(temp), main);
	a = max(a, main);
	// 支缝
	vec3 bc = nv_ramp(0.2 + hx * (0.34 + cr * 0.25));
	col = mix(col, bc, branch * 0.9);
	a = max(a, branch * 0.9);
	// 热光（加色）
	float glow = exp(-d * d * 7.5) * open;
	col += c_body.rgb * glow * 0.6 * hx + c_deep.rgb * exp(-d * d * 1.6) * open * 0.4 * hx;
	col += c_core.rgb * tip * 1.2;
	// 条的四边收掉
	float edge = (1.0 - smoothstep(0.86, 1.0, abs(y))) * smoothstep(0.0, 0.01, x) * (1.0 - smoothstep(0.985, 1.0, x));
	col *= edge * gain;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a * edge, 0.0, 1.0);
}
