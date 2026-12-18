// 苍鸿觉醒终结「一剑开天门」：巨剑劈落时剑身扫出来的那一整面扇形的光（scripts/heroes/cg_gate.gd）。
// 网格是挥剑那个平面里的一段圆环：UV.x = 沿挥剑方向 0（蓄到头）→ 1（劈到底），UV.y = 沿剑身 0（靠柄）→ 1（剑尖）。
// head = 剑身这一刻扫到哪了；它后面 span 这么长的一段亮着，越往后越淡越蓝。剑尖划过的那道外沿最亮。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float head = 0.0;
uniform float span = 0.5;
uniform float fade = 1.0;
uniform vec4 col_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 col_body : source_color = vec4(0.55, 0.82, 1.0, 1.0);
uniform vec4 col_deep : source_color = vec4(0.16, 0.3, 0.85, 1.0);

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

// 平滑的值噪声（第四版：流丝不再按格子一条条断，和 cg_gate_silk.gdshader 是同一种画法）
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = float(hash_u(uint(int(i.x) + 4096) * 1973u + uint(int(i.y) + 4096) * 9277u) & 0xffffu) / 65535.0;
	float b = float(hash_u(uint(int(i.x) + 4097) * 1973u + uint(int(i.y) + 4096) * 9277u) & 0xffffu) / 65535.0;
	float c = float(hash_u(uint(int(i.x) + 4096) * 1973u + uint(int(i.y) + 4097) * 9277u) & 0xffffu) / 65535.0;
	float d = float(hash_u(uint(int(i.x) + 4097) * 1973u + uint(int(i.y) + 4097) * 9277u) & 0xffffu) / 65535.0;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float u = UV.x;
	float r = UV.y;
	float back = (head - u) / max(span, 1e-3);
	// 扫过去的那一头、最后面那一头都是软的
	float a = pow(clamp(1.0 - back, 0.0, 1.0), 1.4) * smoothstep(0.0, 0.03, head - u);
	// 沿挥剑方向拉长的丝（沿剑身方向密）
	float silk = vnoise(vec2(r * 30.0, u * 5.0 - TIME * 1.5));
	float hair = vnoise(vec2(r * 96.0, u * 9.0 - TIME * 2.6));
	float strand = silk * 0.62 + hair * 0.38;
	float thin = mix(1.0, smoothstep(back * 0.75 - 0.15, back * 0.75 + 0.2, strand), smoothstep(0.05, 0.45, back));
	float rad = smoothstep(0.0, 0.22, r) * (0.35 + 0.65 * r);
	float rim = smoothstep(0.9, 0.975, r) * (1.0 - smoothstep(0.975, 1.0, r));
	float lead = 1.0 - smoothstep(0.0, 0.08, back);
	vec3 c = mix(col_body.rgb, col_deep.rgb, smoothstep(0.2, 0.9, back + (strand - 0.5) * 0.3));
	c = mix(c, vec3(1.0, 0.2, 0.9), smoothstep(0.55, 1.0, back) * smoothstep(0.45, 0.8, hair) * 0.8);
	c = mix(c, col_core.rgb, clamp(max(lead, rim * (1.0 - back)) + smoothstep(0.8, 0.95, hair) * 0.5 * (1.0 - back), 0.0, 1.0));
	ALBEDO = c;
	// 起手那一头也淡进来（第十二版：半径放大以后那条直边露在画面里）
	float st0 = smoothstep(0.0, 0.5, u + (strand - 0.5) * 0.3);
	ALPHA = clamp((a * rad * thin * (0.3 + 0.75 * strand) + rim * a + lead * rad * a) * fade * st0, 0.0, 1.0);
}
