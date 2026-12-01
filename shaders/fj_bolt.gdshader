// 法诀 · 雷（scripts/fajue/fj_bolt.gd 搭的折线带子）：落雷、身上窜的小电弧、地上爬的电纹都用它。
// 一条带子横着三层：外沿一圈墨紫（白地 / 亮天上也读得出形状）→ 紫电本色 → 中间一线白芯；
// reveal：先导从上往下「长」出来（只画到 UV.x <= reveal，最前端一点更亮）；glow：主击那一下整条鼓亮。
// blend_mix、亮度封顶，不做加色叠白（叠几道也不会糊成一团白）。
// UV.x：沿着雷走的进度（0 天上 … 1 落点）；UV.y：横向 0 … 1；COLOR.a：这一段的浓淡（分叉的尾巴淡下去）；
// COLOR.r < 0.5 = 外面那一层宽而淡的辉（只有紫色、中间浓两边淡），不画墨边和白芯。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 col_core : source_color = vec4(1.0, 0.98, 1.0, 1.0);
uniform vec4 col_glow : source_color = vec4(0.64, 0.58, 1.0, 1.0);
uniform vec4 col_dark : source_color = vec4(0.1, 0.04, 0.28, 1.0);
uniform float alpha = 1.0;
uniform float reveal = 1.0;
uniform float glow = 0.0;

void fragment() {
	float u = UV.x;
	if (u > reveal + 0.001) {
		discard;
	}
	float v = abs(UV.y - 0.5) * 2.0;
	if (COLOR.r < 0.5) {
		float h = exp(-v * v * 3.2);
		ALBEDO = mix(col_glow.rgb, col_core.rgb, 0.15 + 0.25 * glow);
		ALPHA = clamp(h * (0.2 + 0.22 * glow) * alpha * COLOR.a, 0.0, 1.0);
	} else {
	float aa = max(fwidth(v) * 1.5, 0.05);
	float core = 1.0 - smoothstep(0.16 - aa * 0.5, 0.16 + aa, v);
	float mid = 1.0 - smoothstep(0.42, 0.66, v);
	float outer = 1.0 - smoothstep(0.7, 1.0, v);
	// 先导的最前端：一小截特别亮
	float tip = exp(-(reveal - u) * 40.0) * step(reveal, 0.999);
	vec3 c = mix(col_dark.rgb, col_glow.rgb, mid);
	c = mix(c, col_core.rgb, clamp(core + tip * 0.6, 0.0, 1.0));
	c = mix(c, mix(col_glow.rgb, col_core.rgb, 0.65), glow * mid * 0.5);
	float a = max(max(outer * 0.85, mid * 0.95), core);
	ALBEDO = c;
	ALPHA = clamp(a * alpha * COLOR.a, 0.0, 1.0);
	}
}
