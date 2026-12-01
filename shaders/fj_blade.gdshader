// 法诀 · 飞剑剑身（scripts/fajue/fj_mesh.gd 搭的网格）。
// 三档色 + 假方向光：剑脊压深、刃口一线亮、剑尖更烫，一道道灵光顺着剑脊往剑尖跑。
// 不透明（淡出用抖动丢像素，不进透明队列）；墨线走 next_pass 的 dragon_half_outline。
// UV.x：0 剑脊 … 1 刃口；UV.y：0 剑格 … 1 剑尖；COLOR.r：1 剑身 / 0 剑格剑柄；COLOR.g：1 = 剑首灵珠（发光）；COLOR.b：1 = 剑柄缠绳（压深）。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 col_edge : source_color = vec4(1.0, 0.95, 1.0, 1.0);
uniform vec4 col_body : source_color = vec4(0.58, 0.36, 1.0, 1.0);
uniform vec4 col_dark : source_color = vec4(0.07, 0.03, 0.24, 1.0);
uniform vec4 col_metal : source_color = vec4(0.86, 0.6, 0.2, 1.0);
uniform float glow = 0.0;      // 出手 / 命中时鼓亮一下（0 ~ 1）
uniform float fade = 1.0;      // 1 实 … 0 没
uniform float flow = 2.2;
uniform float seed = 0.0;

float bayer4(vec2 p) {
	return fract(52.9829189 * fract(dot(floor(p), vec2(0.06711056, 0.00583715))));
}

void fragment() {
	if (fade < 0.999 && fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	float e = UV.x;
	float t = UV.y;
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	float lit = clamp(dot(n, normalize(vec3(0.3, 0.75, 0.6))) * 0.5 + 0.5, 0.0, 1.0);
	float rim = pow(1.0 - clamp(abs(n.z), 0.0, 1.0), 2.0);

	float edge = smoothstep(0.74, 0.95, e);
	float run = fract(t * 2.0 - TIME * flow + seed);
	run = smoothstep(0.0, 0.1, run) * (1.0 - smoothstep(0.1, 0.42, run));
	run *= (1.0 - smoothstep(0.0, 0.45, e));

	// 剑脊压深（靛黑）→ 中段剑身本色 → 刃口一线白
	vec3 blade = mix(col_dark.rgb, col_body.rgb, smoothstep(0.02, 0.6, e) * (0.45 + 0.55 * lit));
	blade = mix(blade, mix(col_body.rgb, col_edge.rgb, 0.45), run * 0.8);
	blade = mix(blade, col_edge.rgb, edge);
	blade += col_body.rgb * rim * 0.25 + col_edge.rgb * pow(t, 5.0) * 0.3;

	vec3 metal = mix(col_dark.rgb, col_metal.rgb, 0.1 + 0.5 * lit * lit) + col_metal.rgb * rim * 0.22;
	metal = mix(metal, col_dark.rgb * (0.6 + 0.8 * lit), COLOR.b);
	vec3 gem = mix(col_dark.rgb, col_body.rgb, 0.55 + 0.35 * lit) * (0.85 + 0.25 * sin(TIME * 6.0 + seed * 9.0));

	vec3 c = mix(metal, blade, COLOR.r);
	c = mix(c, gem, COLOR.g);
	c = mix(c, mix(col_body.rgb, col_edge.rgb, 0.7), clamp(glow, 0.0, 1.0) * 0.55 * COLOR.r);
	ALBEDO = c;
}
