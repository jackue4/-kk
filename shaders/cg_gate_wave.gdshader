// 苍鸿（剑）觉醒终结「一剑开天门」第六版（2026-12-14 夜，scripts/heroes/cg_gate.gd）：猛的光波 / 火柱。
// 负责人看完第五版：「结尾的时候是一个很长的光波劈下去，有个张弛的感觉，然后地爆天星，一个很猛的光波喷射出来，现在结尾的光波软绵绵的」。
// 丝绸那张（cg_gate_silk）全是软过渡、慢慢绽开，拿来画「猛」的东西没有劲。这一张是硬的：
//   一整块实心的光，边上是一条条顺着流向拉长的火舌，里面三层套着 —— 白热的芯 / 亮粉 / 赤，最外一圈深赤勾边；
//   三层是同一片火焰噪声的三道等高线（所以边是顺的、一层套一层，不是锯齿台阶）；身子里一道道白线顺着往梢上冲（看得出速度）；整体带一点快闪。
// 贴在一张面片上（下边是根、上边是梢，UV.y 1 → 0）：半宽 = mix(w0, w1, 高度^curve) × open（占面片半宽）。
//   w0 大 w1 小 = 上细下粗的火柱 / 地上蹿起来的尖刺；w0 小 w1 大 = 从剑上甩出去、越远越宽的那道长光波。
//   rise 0 → 1 从根冲到梢；fade 0 → 1 收细、断成几截火舌散掉；white 往白热推。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float open = 1.0;
uniform float rise = 1.0;
uniform float fade = 0.0;
uniform float w0 = 0.5;
uniform float w1 = 0.08;
uniform float curve = 0.7;
uniform float flow = 6.0;
uniform float jag = 0.35;
uniform float white = 0.0;
uniform float sway = 0.3;                  // 整根左右甩多少（绷着的光波给 0：笔直一线）
uniform float tip = 0.9;
uniform float seed = 0.0;
uniform float alpha = 1.0;
uniform vec4 c_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.7, 0.8, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.05, 0.16, 1.0);
uniform vec4 c_edge : source_color = vec4(0.5, 0.0, 0.1, 1.0);
uniform vec4 c_rim : source_color = vec4(1.0, 0.2, 0.9, 1.0);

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

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float y = 1.0 - UV.y;
	float t = TIME * flow;
	float so = seed * 37.0;
	// 快闪：整体一鼓一鼓
	float flick = 1.0 + 0.05 * sin(TIME * 53.0 + so) + 0.04 * sin(TIME * 31.0 + so * 2.0);
	float w = mix(w0, w1, pow(clamp(y, 0.0, 1.0), curve)) * open * flick * (1.0 - fade * 0.7);
	w = max(w, 2e-3);
	// 整根左右甩一点（越往梢越明显）
	float xs = x + (vnoise(vec2(y * 2.2 - t * 0.5, so)) - 0.5) * sway * w * y;
	float s = xs / w;
	float as = abs(s);
	// 火焰：离中线多远 + 一片顺着流向拉长、往梢上跑的噪声（两层：大火舌 + 小火舌；往外的同时往梢上斜）
	float fy = y - as * 0.05;
	float n1 = vnoise(vec2(s * 1.6 + so, fy * 3.2 - t));
	float n2 = vnoise(vec2(s * 4.3 + so * 1.7 + 9.0, fy * 8.0 - t * 1.7));
	float f = (1.0 - as) + (n1 * 0.68 + n2 * 0.32 - 0.5) * jag * 2.0 * (0.45 + 0.55 * y);
	float aa = 0.03;
	float in_out = smoothstep(0.0, aa, f);
	float in_body = smoothstep(0.1, 0.1 + aa, f);
	float in_hot = smoothstep(0.44, 0.44 + aa * 2.0, f);
	float in_core = smoothstep(0.7, 0.7 + aa * 2.0, f);
	// 颜色：深赤勾边 → 赤 → 亮粉 → 白热
	vec3 col = mix(c_edge.rgb, c_body.rgb, in_body);
	// 赤的那一层里偶尔一截品红
	col = mix(col, c_rim.rgb, in_body * (1.0 - in_hot) * smoothstep(0.58, 0.8, vnoise(vec2(s * 2.0 + so + 3.0, y * 2.4 - t * 0.7))) * 0.75);
	// 几道深色的缝（赤的那一层里）：有明有暗才不是一块
	float seam = vnoise(vec2(s * 6.0 + so * 2.0 + 13.0, y * 1.6 - t * 1.1));
	col = mix(col, c_edge.rgb, smoothstep(0.7, 0.86, seam) * 0.6 * in_body * (1.0 - in_hot));
	col = mix(col, c_hot.rgb, in_hot);
	col = mix(col, c_core.rgb, in_core);
	// 身子里一道道白线顺着往梢上冲
	float streak = vnoise(vec2(s * 15.0 + so, y * 2.2 - t * 1.6));
	col = mix(col, c_core.rgb, smoothstep(0.68, 0.86, streak) * 0.7 * in_body);
	col = mix(col, c_core.rgb, clamp(white, 0.0, 1.0) * (0.5 + 0.5 * in_hot) * in_body);
	float a = in_out;
	a *= smoothstep(0.0, 0.015, y);
	// 从根冲到梢：没到的地方没有，头上那一截白
	float head = y - rise * 1.1 + (n2 - 0.5) * 0.08;
	a *= 1.0 - smoothstep(-0.02, 0.0, head);
	float hb = (1.0 - smoothstep(0.0, 0.1, -head)) * (1.0 - smoothstep(0.9, 1.0, rise));
	col = mix(col, c_core.rgb, hb * 0.9);
	a *= 1.0 - smoothstep(tip, 1.0, y);
	// 散：断成几截火舌
	float br = vnoise(vec2(s * 2.0 + so, y * 3.0 - t * 0.9));
	a *= 1.0 - smoothstep(br * 0.9 + 0.25, br * 0.9 + 0.4, fade * 1.3);
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
