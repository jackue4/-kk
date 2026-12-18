// 苍鸿（剑）觉醒终结「一剑开天门」第十二版（2026-12-15，scripts/heroes/cg_gate.gd）：地爆天星的分层光柱。
// 负责人：「最后爆下去的光柱要有点层次感……效果表现参考我发你的图片来做」。图二：根上宽、往上收的一座光锥，一层套一层 ——
//   最外面一层半透的纱（有斜着的褶子、参差的边、边上一丝亮线）→ 里面一层更亮更窄的 → 正中两三股拧着往上走的白热光，在根上并成一团；
//   一两道细带绕着柱子盘上去（只画转到前面的那半圈）。
// 一张面片，全部按米算（wid × len 米，下边是根）；几层在这里面自己叠好再交出去，只花一层的填充。
//   rise 从根冲到梢；fade 收细、一条条散；open 冲出来那一下可以 > 1
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float open = 1.0;
uniform float rise = 1.0;
uniform float fade = 0.0;
uniform float len = 120.0;
uniform float wid = 100.0;
uniform float r_base = 13.0;               // 根上比柱身多宽出来多少米
uniform float r_top = 6.4;                 // 柱身的半宽（米）
uniform float flare = 19.0;                // 多高以内收上去（米）
uniform float flow = 1.0;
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

// 一层盖在上面（预乘）
void over(inout vec3 c, inout float a, vec3 lc, float la) {
	la = clamp(la, 0.0, 1.0);
	c = lc * la + c * (1.0 - la);
	a = la + a * (1.0 - la);
}

void fragment() {
	float m = (1.0 - UV.y) * len;
	float xm = (UV.x - 0.5) * wid;
	float t = TIME * flow;
	float so = seed * 37.0;
	float hw = (r_top + r_base * exp(-m / flare)) * open * (1.0 - 0.6 * fade);
	float s = xm / max(hw, 0.05);
	float as = abs(s);
	if (as > 3.2) {
		discard;
	}
	vec3 c = vec3(0.0);
	float a = 0.0;
	// 光晕
	over(c, a, c_body.rgb, exp(-max(as - 0.7, 0.0) * 2.3) * 0.34 * (1.0 - smoothstep(2.2, 3.2, as)));
	// 外面那层纱：褶子斜着往上走；边参差，一片片往外撇
	float e1 = vnoise(vec2(sign(s) * 5.0 + so, m * 0.16 - t * 1.6));
	float e2 = vnoise(vec2(s * 5.0 + so, m * 0.3 - t * 3.2));
	float lim = 0.84 + (e1 - 0.35) * 0.42 + (e2 - 0.5) * 0.16;
	float veil = 1.0 - smoothstep(lim - 0.05, lim, as);
	float fold = vnoise(vec2(s * 3.4 + m * 0.07 + so, m * 0.035 - t * 0.9));
	float fold2 = vnoise(vec2(s * 10.0 - m * 0.05 + so * 1.4, m * 0.045 - t * 1.5));
	float fib = vnoise(vec2(s * 31.0 + m * 0.04 + so * 2.0, m * 0.04 - t * 2.4));
	float fd = fold * 0.45 + fold2 * 0.35 + fib * 0.2;
	// 褶子的暗面压到深赤、亮面才是赤，最亮的只剩一根根细丝 —— 整片平涂就成色块了
	vec3 vc = mix(c_edge.rgb * 0.7, c_body.rgb, smoothstep(0.32, 0.62, fd));
	vc = mix(vc, c_rim.rgb, smoothstep(0.62, 0.8, fold2) * 0.4);
	vc = mix(vc, c_hot.rgb, smoothstep(0.64, 0.82, fib * 0.6 + fold2 * 0.4) * 0.8);
	over(c, a, vc, veil * mix(0.4, 0.84, smoothstep(0.3, 0.64, fd)));
	// 纱边上一丝亮线
	float line = (1.0 - smoothstep(0.0, 0.05, abs(as - lim + 0.05))) * smoothstep(0.35, 0.6, e1);
	over(c, a, c_hot.rgb, line * 0.9);
	// 第二层：窄一半、更亮，整层左右慢慢摆
	float s2 = s + (vnoise(vec2(m * 0.06 - t * 0.8, so + 3.0)) - 0.5) * 0.36;
	float f2 = vnoise(vec2(s2 * 7.0 + so * 2.0, m * 0.06 - t * 2.6));
	float lim2 = 0.44 + (f2 - 0.5) * 0.36;
	float mid = 1.0 - smoothstep(lim2 - 0.12, lim2, abs(s2));
	float mh = f2 * 0.6 + fib * 0.4 + 0.22 * (1.0 - abs(s2) * 2.2);
	vec3 mc = mix(c_body.rgb, c_hot.rgb, smoothstep(0.46, 0.76, mh));
	over(c, a, mc, mid * mix(0.55, 0.85, smoothstep(0.4, 0.7, mh)));
	// 正中几股白热的光：各走各的弯，粗细一路在变，根上并成一团
	float join = smoothstep(0.0, 16.0, m);
	float core = 0.0;
	float glow = 0.0;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float cx = (vnoise(vec2(m * 0.055 - t * (0.9 + 0.3 * fi), so + fi * 7.0)) - 0.5) * 0.8 * join + (fi - 1.0) * 0.17 * join;
		float tk = (0.03 + 0.1 * vnoise(vec2(m * 0.09 - t * 1.9, so + fi * 5.0 + 2.0))) * mix(1.9, 1.0, join) * (i == 1 ? 1.35 : 0.8);
		float d = abs(s - cx);
		core = max(core, 1.0 - smoothstep(tk * 0.55, tk, d));
		glow = max(glow, 1.0 - smoothstep(tk, tk + 0.13, d));
	}
	over(c, a, mix(c_body.rgb, c_hot.rgb, 0.75), glow * 0.75);
	// 顺着往上蹿的细白丝
	float hair = smoothstep(0.74, 0.88, vnoise(vec2(s * 21.0 + so, m * 0.06 - t * 5.0))) * (1.0 - smoothstep(0.3, 0.8, as));
	over(c, a, c_core.rgb, hair * 0.5);
	over(c, a, c_core.rgb, core);
	// 绕着柱子盘上去的两道细带（转到背后的那半圈不画）
	for (int j = 0; j < 2; j++) {
		float fj = float(j);
		float ph = m * (0.13 + 0.05 * fj) - t * 2.2 + fj * 2.6 + so;
		float px = sin(ph) * (1.04 + 0.1 * fj);
		float fr = smoothstep(0.0, 0.5, cos(ph));
		float slope = 1.0 + abs(cos(ph)) * 1.6;
		float bd = 1.0 - smoothstep(0.01, 0.032, abs(s - px) / slope);
		over(c, a, mix(c_hot.rgb, c_core.rgb, 0.35), bd * fr * 0.8);
	}
	// 根上那一团
	float blob = exp(-(xm * xm / 20.0 + m * m / 52.0) / max(open * open, 0.2));
	over(c, a, mix(c_hot.rgb, c_core.rgb, smoothstep(0.25, 0.6, blob)), smoothstep(0.08, 0.5, blob));
	a = clamp(a, 0.0, 1.0);
	vec3 col = c / max(a, 1e-3);
	// 从根冲到梢、梢上淡没、根上别齐刷刷切一刀
	a *= 1.0 - smoothstep(-5.0, 0.0, m - rise * (len + 8.0) + (e2 - 0.5) * 8.0);
	a *= 1.0 - smoothstep(0.7, 1.0, 1.0 - UV.y);
	a *= smoothstep(0.0, 1.2, m);
	// 散
	a *= 1.0 - smoothstep(fd - 0.15, fd + 0.15, fade * 1.35 - 0.16);
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
