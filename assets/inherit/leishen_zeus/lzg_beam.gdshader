// 雷神的粗雷柱 / 雷矢尾流（lz_grand.beam / tail）：一张绕轴朝镜头的长面片，节点原点 = 起点、−Z = 朝终点。
// 白芯一丝（一直在抖）+ 顺轴冲的丝流（边上被噪声啃掉，不是一根实心管子）+ 两条绕着柱子转的电螺旋 + 淡晕。
// k 0 → 1 = 这一道的一生（猛地撑开 → 稳住 → 收成一线）；head 0 → 1 = 冲到哪了；taper 1 = 尾流（越往后越细越淡）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float len = 10.0;
uniform float wid = 1.0;         // 半宽（米）：丝流的外缘
uniform float t = 0.0;
uniform float k = 0.3;
uniform float head = 1.0;
uniform float taper = 0.0;
uniform float seed = 0.0;
uniform float helix = 1.0;
uniform float hold = 0.0;        // 1 = 不看 k，一直撑着
const float PAD = 1.7;

void vertex() {
	vec3 a = MODEL_MATRIX[3].xyz;
	vec3 dir = -normalize(MODEL_MATRIX[2].xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 side = cross(dir, cam - (a + dir * len * 0.5));
	float sl = length(side);
	side = sl > 0.0001 ? side / sl : vec3(1.0, 0.0, 0.0);
	vec3 wp = a + dir * len * UV.y + side * (UV.x * 2.0 - 1.0) * wid * PAD;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float x = (UV.x * 2.0 - 1.0) * PAD;
	float y = UV.y;
	float ym = y * len;
	float env = mix(smoothstep(0.0, 0.1, k) * (1.0 + 0.35 * (1.0 - smoothstep(0.08, 0.25, k))) * (1.0 - smoothstep(0.55, 1.0, k)), 1.0, hold);
	float tp = mix(1.0, pow(max(1.0 - y, 0.0), 0.8), taper);
	float bw = max(env * tp, 0.001);
	// 整根轻轻抖
	float wob = (texture(nz_a, vec2(ym * 0.035 / max(wid, 0.2) - t * 1.7, seed)).r - 0.5) * 0.35 * tp;
	float xx = x - wob;
	float ax = abs(xx) / bw;
	// 顺轴的丝
	float sc = 1.0 / max(wid, 0.25);
	float s1 = texture(nz_b, vec2(ym * 0.05 * sc - t * 3.2 + seed, xx * 0.35 + seed * 2.0)).r;
	float s2 = texture(nz_b, vec2(ym * 0.09 * sc - t * 4.6, xx * 0.9 - seed)).r;
	float fil = s1 * 0.6 + s2 * 0.4;
	float ed = ax + (0.5 - fil) * 0.9;
	float body = 1.0 - smoothstep(0.55, 0.78, ed);
	float lite_ = 1.0 - smoothstep(0.28, 0.42, ed);
	float core = 1.0 - smoothstep(0.09, 0.15, ax + (0.5 - s2) * 0.14);
	// 外面零散的丝
	float str = smoothstep(0.6, 0.7, s2) * (1.0 - smoothstep(0.7, 1.45, ax)) * env;
	// 两条电螺旋
	float hx = 0.0;
	float hb = 0.0;
	for (int i = 0; i < 2; i++) {
		float ph = ym * 1.5 * sc - t * 15.0 + float(i) * PI + seed * 6.0;
		float jz = (nc_zig(ym * 2.4 * sc + float(i) * 9.0, floor(t * 14.0)) - 0.5) * 0.22;
		float d = abs(xx / bw - (sin(ph) * 0.95 + jz)) * bw * wid / max(length(vec2(1.0, cos(ph) * 1.5)), 1.0);
		float fr = smoothstep(-0.3, 0.2, cos(ph));
		float lw = 0.028 + 0.012 * wid;
		hx = max(hx, (1.0 - smoothstep(lw * 0.5, lw, d)) * mix(0.25, 1.0, fr));
		hb = max(hb, exp(-d / lw * 0.5) * mix(0.1, 0.5, fr));
	}
	hx *= helix * env;
	hb *= helix * env;
	float a = body * 0.82;
	vec3 col = mix(c_body.rgb, c_light.rgb, lite_) * a;
	col = mix(col, c_deep.rgb * a, (1.0 - smoothstep(0.35, 0.5, fil)) * body * 0.5);
	col = mix(col, mix(c_light.rgb, vec3(1.0), 0.6), str * 0.8);
	a = max(a, str * 0.75);
	col = mix(col, mix(c_acc.rgb, vec3(1.0), hx * 0.55), hx);
	a = max(a, hx);
	col = mix(col, vec3(1.0), core);
	a = max(a, core);
	vec3 gl = c_body.rgb * exp(-ax * 2.1) * 0.5 * env + c_acc.rgb * hb * 0.5;
	col += gl * (1.0 - a);
	// 冲到哪 + 两头
	float hd = 1.0 - smoothstep(head - 0.03, head + 0.01, y + (fil - 0.5) * 0.06);
	float ends = smoothstep(0.0, 0.02, y) * (1.0 - smoothstep(0.985, 1.0, y) * (1.0 - taper));
	ends *= mix(1.0, 1.0 - smoothstep(0.3, 1.0, y), taper);
	col *= hd * ends;
	a *= hd * ends;
	float cut = 1.0 - smoothstep(PAD * 0.8, PAD, abs(x));
	ALBEDO = col * cut;
	ALPHA = clamp(a * cut, 0.0, 1.0);
}
