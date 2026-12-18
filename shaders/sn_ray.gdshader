// 拳（日曜）的激光身子（2026-12-15 第三版，scripts/heroes/sn_fx.gd 的 heat）。负责人给的三张参考图：
// 一股裂开的熔金：白热的芯忽粗忽细、边上烧成毛絮，中间夹着几道墨色的裂带，外面一圈蓝紫的流线和光晕。
// 一张沿光束的面片（脚本每帧让它朝着镜头）；UV.y 1 → 0 = 从眼睛到打中处，按米算纹理，光束变长纹理不拉伸。
//   mode 0 = 熔金的芯；mode 1 = 外面那一层（墨带 + 蓝紫流线 + 光晕，画在芯后面）
//   pw 攒了几成力；ink 墨带多重；cool 蓝紫多重（普通热视线 = 0）；rise / fade 出来 / 收掉
// 噪声用 NovaFx 的两张图（不在片元里现算，网页 / 手机也跑得动）。预乘混合：墨带真的挡住后面，光是加上去的。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float open = 1.0;
uniform float rise = 1.0;
uniform float fade = 0.0;
uniform float seed = 0.0;
uniform float mode = 0.0;
uniform float blen = 30.0;      // 光束多长（米）
uniform float pw = 0.0;
uniform float ink = 1.0;
uniform float cool = 1.0;
uniform float neck = 5.0;       // 离眼睛多少米才张到全宽
uniform float flow = 1.0;
uniform vec4 c_cool : source_color = vec4(0.16, 0.5, 1.0, 1.0);
uniform vec4 c_vio : source_color = vec4(0.46, 0.2, 1.0, 1.0);

void fragment() {
	float y = 1.0 - UV.y;
	float v = y * blen;
	float t = TIME * flow;
	float nk = mix(0.16, 1.0, smoothstep(0.0, neck, v));
	float x = (UV.x - 0.5) * 2.0 / nk;
	// 整股左右扭，越往前扭得越开
	float wob = texture(nz_a, vec2(v * 0.021 - t * 0.85, seed)).r - 0.5;
	float wob2 = texture(nz_a, vec2(v * 0.06 - t * 1.5, seed + 0.37)).r - 0.5;
	x += (wob * 0.75 + wob2 * 0.35) * smoothstep(0.5, 9.0, v);
	float ax = abs(x);
	float w1 = texture(nz_a, vec2(v * 0.034 - t * 1.0 + seed, x * 0.16 + seed * 3.0)).r;
	float ends = smoothstep(0.0, 0.7, v) * (1.0 - smoothstep(blen - 1.2, blen, v));
	ends *= 1.0 - smoothstep(rise * 1.04 - 0.04, rise * 1.04, y);
	float er = fade * 1.5;
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (mode < 0.5) {
		float tongue = texture(nz_b, vec2(x * 0.3 + (w1 - 0.5) * 0.7 + seed, v * 0.05 - t * 1.7)).g;
		float streak = texture(nz_b, vec2(v * 0.024 - t * 2.1, x * 0.42 + (w1 - 0.5) * 0.35 + seed * 2.0)).r;
		float fil = texture(nz_a, vec2(v * 0.07 - t * 2.2, x * 0.3 + (w1 - 0.5) * 0.9 + seed * 5.0)).b;
		float cw = mix(0.34, 0.56, pw);
		float b = 1.0 - ax / cw + (tongue - 0.45) * 1.15 + (streak - 0.5) * 0.7 + (fil - 0.4) * 0.5;
		b -= er + (1.0 - open) * 0.6;
		float body = smoothstep(0.0, 0.1, b) * ends;
		// 裂口：芯里面撕开的一道道暗缝，露出后面的墨
		float crack = texture(nz_a, vec2(v * 0.045 - t * 1.25 + seed * 7.0, x * 0.5 + (w1 - 0.5) * 1.1)).b;
		float cut = smoothstep(0.52, 0.62, crack) * ink * smoothstep(0.06, 0.3, ax) * smoothstep(2.5, 7.0, v);
		float heat = clamp(0.4 + b * 0.62 - cut * 0.5, 0.0, 1.0);
		col = nv_ramp(heat) * 1.18 * body;
		a = body * 0.96;
		col *= 1.0 - cut * 0.82;
		// 贴着身子的一层橙光
		float glow = exp(-ax * ax * 5.5) * ends * (1.0 - fade);
		col += c_body.rgb * glow * 0.38;
		a = max(a, glow * 0.12);
	} else {
		// 墨色的裂带：一片片撕开的黑，边上烧着
		float n = texture(nz_a, vec2(v * 0.026 - t * 0.8 + seed * 5.0, x * 0.3 + (w1 - 0.5) * 0.9)).r;
		float n2 = texture(nz_b, vec2(v * 0.035 - t * 1.4, x * 0.55 + (w1 - 0.5) * 0.5 + seed)).r;
		float m = n * 0.7 + n2 * 0.45;
		float belt = smoothstep(0.1, 0.24, ax) * (1.0 - smoothstep(0.5, 0.82, ax));
		float th = mix(0.66, 0.56, pw) + er * 0.4;
		float ik = smoothstep(th, th + 0.05, m * mix(0.8, 1.0, belt)) * belt * ink * ends * smoothstep(2.0, 6.0, v);
		float rim = smoothstep(th - 0.035, th, m * mix(0.8, 1.0, belt)) * (1.0 - smoothstep(th, th + 0.05, m * mix(0.8, 1.0, belt))) * belt * ink * ends * smoothstep(2.0, 6.0, v);
		// 蓝紫的流线：很长、很细，冲得比芯快
		float l1 = texture(nz_b, vec2(v * 0.011 - t * 1.9, x * 0.95 + seed * 4.0)).r;
		float ln = smoothstep(0.62, 0.86, l1) * (1.0 - smoothstep(0.55, 1.0, ax)) * ends * (1.0 - fade);
		float halo = exp(-ax * ax * 4.2) * (1.0 - smoothstep(0.8, 1.0, ax)) * ends * (1.0 - fade);
		vec3 cc = mix(c_cool.rgb, c_vio.rgb, clamp(w1 * 1.6 - 0.3, 0.0, 1.0));
		col = cc * (halo * 0.42 + ln * 1.1) * cool * mix(0.75, 1.15, pw) + vec3(0.55, 0.8, 1.0) * ln * ln * 0.5 * cool;
		col = mix(col, vec3(0.018, 0.006, 0.03), ik * 0.94);
		col += c_body.rgb * rim * 0.95;
		a = max(ik * 0.94, halo * 0.2 * cool);
		// 面片边上收干净
		float edge = 1.0 - smoothstep(0.86, 1.0, abs(UV.x - 0.5) * 2.0);
		col *= edge;
		a *= edge;
	}
	ALBEDO = nv_tone(col * gain);
	ALPHA = clamp(a, 0.0, 1.0);
}
