// 苍鸿（剑）觉醒终结「一剑开天门」第四版（2026-12-14 晚，scripts/heroes/cg_gate.gd）：举在头顶的那柄巨剑 —— 一柄光凝成的剑。
// 第二、三版是墨黑的剑身 + 一格格铭文 + 平涂的赤焰、按 1/14 秒一格跳，负责人：「一块一块的表现，看起来整体不协调」。
// 这一版和落点那一蓬光是同一种画法（shaders/cg_gate_silk.gdshader）：没有硬边、不跳格，全是顺着剑身往剑尖流的丝。
// 整柄在一张面片上（下边是剑首、上边是剑尖，UV.y 1 → 0）：
//   轮廓：剑身（往剑尖收）+ 剑格（一道横着绽开的光）+ 剑柄
//   里面：正中一道白热的芯，往刃口是赤色的丝，刃口一圈又亮起来
//   外面：贴着轮廓往上流的光焰 —— 赤 → 品红 → 紫，散成发丝，夹着几道墨丝；再外面一层淡淡的赤晕
//   form  0 → 1 从剑首往剑尖凝出来；jet 喷着的劲：凝到的那一截是一团往两边喷开的白光，外面的光焰更宽、流得更快
//   heat  0 → 1 整柄烧成白热；fade 0 → 1 一根根丝散掉
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float form = 1.0;
uniform float heat = 0.0;
uniform float fade = 0.0;
uniform float jet = 0.0;
uniform float seed = 0.0;
uniform vec4 c_red : source_color = vec4(1.0, 0.03, 0.12, 1.0);
uniform vec4 c_deep : source_color = vec4(0.5, 0.0, 0.07, 1.0);
uniform vec4 c_pink : source_color = vec4(1.0, 0.56, 0.72, 1.0);
uniform vec4 c_mag : source_color = vec4(1.0, 0.2, 0.9, 1.0);
uniform vec4 c_vio : source_color = vec4(0.5, 0.2, 1.0, 1.0);
uniform vec4 c_ink : source_color = vec4(0.045, 0.0, 0.035, 1.0);

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash1(float a, float b) {
	return float(hash_u(uint(int(a) + 8192) * 1973u + uint(int(b) + 8192) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash1(i.x, i.y);
	float b = hash1(i.x + 1.0, i.y);
	float c = hash1(i.x, i.y + 1.0);
	float d = hash1(i.x + 1.0, i.y + 1.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 轮廓的半宽（面片半宽的几成）：剑身往剑尖收、剑格是一道横着绽开的光、剑柄细细一截
float half_w(float y) {
	float taper = 1.0 - pow(smoothstep(0.7, 1.0, y), 1.25);
	float body = mix(0.27, 0.2, smoothstep(0.14, 0.76, y)) * taper * smoothstep(0.1, 0.14, y);
	float gy = (y - 0.118) / 0.017;
	float guard = 0.6 * exp(-gy * gy);
	float grip = 0.05 * (1.0 - smoothstep(0.095, 0.12, y)) * smoothstep(0.0, 0.012, y);
	return max(max(body, guard), grip);
}

void fragment() {
	float so = seed * 41.0;
	float xs = (UV.x - 0.5) * 2.0;
	float d = abs(xs);
	float y = 1.0 - UV.y;
	float t = TIME;
	float hw = half_w(y);
	// 沿剑身往剑尖流的丝
	float n_fold = vnoise(vec2(xs * 5.0 + so, y * 7.0 - t * (1.1 + 1.2 * jet)));
	float n_silk = vnoise(vec2(xs * 26.0 + so + 9.0, y * 14.0 - t * (2.4 + 2.6 * jet)));
	float n_hair = vnoise(vec2(xs * 80.0 + so + 3.0, y * 26.0 - t * (4.2 + 4.0 * jet)));
	float strand = n_silk * 0.62 + n_hair * 0.38;
	// 凝到哪了
	float yf = form * 1.06 + (strand - 0.5) * 0.035;
	float lead = yf - y;
	float head = (1.0 - smoothstep(0.0, 0.1 + 0.1 * jet, lead)) * (1.0 - smoothstep(0.92, 1.0, form));
	// 里面
	float dn = d / max(hw, 1e-4);
	float cw = mix(0.34, 1.05, clamp(heat, 0.0, 1.0));
	vec3 inside = mix(c_deep.rgb, c_red.rgb, smoothstep(0.2, 0.7, n_fold * 0.55 + strand * 0.45));
	inside = mix(inside, c_pink.rgb, smoothstep(0.72, 0.98, dn) * 0.85);                  // 刃口亮起来
	inside = mix(inside, vec3(1.0), 1.0 - smoothstep(cw * 0.55, cw, dn + (strand - 0.5) * 0.18));   // 白热的芯（边是丝状的）
	inside = mix(inside, vec3(1.0), smoothstep(0.8, 0.95, n_hair) * 0.5);                 // 身子里几根白丝
	// 外面：光焰
	float e = d - hw;
	float on_blade = smoothstep(0.02, 0.1, y);
	float aw = (0.11 + 0.1 * jet + 0.06 * heat) * (0.4 + 1.2 * n_silk) * (1.0 + 2.6 * head * jet) * on_blade;
	float g = 1.0 - smoothstep(0.0, max(aw, 1e-4), e + (n_hair - 0.5) * 0.03);
	vec3 aura = mix(c_vio.rgb, c_mag.rgb, smoothstep(0.1, 0.55, g));
	aura = mix(aura, c_red.rgb, smoothstep(0.4, 0.8, g));
	aura = mix(aura, c_pink.rgb, smoothstep(0.82, 1.0, g));
	float inkn = vnoise(vec2(xs * 9.0 + so + 20.0, y * 5.0 - t * 1.3));
	aura = mix(aura, c_ink.rgb, smoothstep(0.7, 0.86, inkn) * (1.0 - smoothstep(0.6, 0.95, g)) * 0.9);
	float halo = exp(-max(e, 0.0) * 9.0) * (0.16 + 0.22 * heat + 0.14 * jet) * on_blade;
	float a_out = max(pow(g, 1.25), halo);
	aura = mix(c_red.rgb, aura, smoothstep(0.0, 0.25, g));
	// 里外接起来（轮廓上平滑过渡，不留一条硬边）
	float in_k = 1.0 - smoothstep(0.96, 1.04, dn);
	vec3 col = mix(aura, inside, in_k);
	float a = mix(a_out, 1.0, in_k);
	// 白热：外面的光焰也发粉
	col = mix(col, mix(c_pink.rgb, vec3(1.0), in_k), clamp(heat, 0.0, 1.0) * (0.35 + 0.65 * in_k) * 0.9);
	// 凝到的那一截：白
	col = mix(col, vec3(1.0), head * 0.9);
	a *= 1.0 - smoothstep(-0.03, 0.0, -lead);
	// 散：一根根丝断掉
	float er = strand * 0.7 + n_fold * 0.3;
	a *= 1.0 - smoothstep(er * 0.85, er * 0.85 + 0.2, fade * 1.1);
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
