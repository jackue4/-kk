// 金刚佛掌第二版（2026-11-30 晚）的贴花 / 光片：一个着色器按 mode 画几样东西，省得每样各编一次（手机网页第一次画到才现编）。
//   mode 0 莲花：八瓣外层 + 八瓣内层 + 莲蓬，瓣尖亮、瓣缘一道墨线（步步生莲的脚印、站定时脚下的莲台光）
//   mode 1 曼荼罗：外圈双环 + 一圈转着的「梵文」方块字 + 八道金刚杵辐 + 内环 + 中心卍；reveal 从中心往外铺开、铺到的前沿一道亮线（法相 / 不动明王的地面阵）
//   mode 2 火光：一圈往外窜的火舌（椭圆，aspect = 横 / 竖），白芯 → 金 → 赤 → 外缘一道墨红边（不动明王的火光背、拳头上的佛光、收势往外扫的火环）
//   mode 3 纯色压暗（如来神掌落掌前「天色一暗」的那一层罩子）
//   mode 4 空间裂口：竖着的一道椭圆裂缝，里面是幽暗的虚空、边上一圈金线 + 毛刺（金刚臂从里面伸出来）
// 颜色都带 source_color（两档渲染器看到的一样）；噪声查烘好的 fx/cine/cine_noise.png（R = 四层分形，8 单位一周期），不现算。
// MultiMesh 用（inst = true）：实例色 COLOR.rgb 乘本色、COLOR.a 乘透明度（脚印一个一个各自淡掉，一次绘制）。
// 不读屏幕、不写深度、blend_mix：亮背景上靠墨边读形状。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform vec4 col : source_color = vec4(1.0, 0.76, 0.32, 1.0);     // 本色
uniform vec4 hot : source_color = vec4(1.0, 0.96, 0.78, 1.0);     // 亮芯 / 前沿
uniform vec4 ink : source_color = vec4(0.1, 0.045, 0.015, 1.0);   // 墨边
uniform vec4 deep : source_color = vec4(0.62, 0.12, 0.03, 1.0);   // 火的赤 / 虚空里的暗光
uniform float alpha = 1.0;
uniform float reveal = 1.0;      // 曼荼罗铺到哪（0 … 1）/ 莲花开合 / 裂口张开
uniform float spin = 0.0;        // 整体转角（弧度）
uniform float aspect = 1.0;      // 火光背 / 裂口：横 / 竖
uniform float ring_r = 0.62;     // 火环半径（UV 单位，-1 … 1）
uniform float flare = 0.0;       // 一下鼓亮（反震 / 蓄满）
uniform float fill = 0.12;       // 曼荼罗 / 莲台的底色多浓
uniform bool billboard = false;
uniform bool inst = false;
uniform float disc = 0.0;        // mode 3 用：> 0 = 圆形、边缘软（贴地的压暗；0 = 整张方片，「天色一暗」的罩子）
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying vec4 v_col;

void vertex() {
	v_col = inst ? COLOR : vec4(1.0);
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

const float TAU_ = 6.2831853;

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// 卍：p 在 [-1, 1]
float wan(vec2 p) {
	float w = 0.22;
	float a = step(abs(p.x), w) * step(abs(p.y), 1.0);
	a = max(a, step(abs(p.y), w) * step(abs(p.x), 1.0));
	a = max(a, step(abs(p.y - 1.0 + w), w) * step(-1.0, p.x) * step(p.x, 0.0));
	a = max(a, step(abs(p.x + 1.0 - w), w) * step(-1.0, p.y) * step(p.y, 0.0));
	a = max(a, step(abs(p.y + 1.0 - w), w) * step(0.0, p.x) * step(p.x, 1.0));
	a = max(a, step(abs(p.x - 1.0 + w), w) * step(0.0, p.y) * step(p.y, 1.0));
	return a;
}

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// 一道圆环线（半径 r0、半宽 w），带抗锯齿
float ring(float r, float r0, float w, float aa) {
	return 1.0 - smoothstep(w - aa, w + aa, abs(r - r0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 c = col.rgb;
	float a = 0.0;
	if (mode == 0) {
		// ---- 莲花 ----
		vec2 q = rot(p, spin);
		float r = length(q);
		float ang = atan(q.y, q.x);
		float op = clamp(reveal, 0.0, 1.0);
		float aa = fwidth(r) * 1.5 + 0.004;
		float f = fract(ang / TAU_ * 8.0 + 0.5) - 0.5;
		float rp = mix(0.4, 0.97, pow(cos(f * 3.14159), 1.6)) * mix(0.55, 1.0, op);
		float f2 = fract(ang / TAU_ * 8.0) - 0.5;
		float rq = mix(0.26, 0.66, pow(cos(f2 * 3.14159), 1.6)) * mix(0.5, 1.0, op);
		float outer = 1.0 - smoothstep(rp - aa, rp + aa, r);
		float inner = 1.0 - smoothstep(rq - aa, rq + aa, r);
		float pod = 1.0 - smoothstep(0.2 - aa, 0.2 + aa, r);
		float edge_o = outer * smoothstep(rp - 0.09, rp - 0.02, r);
		float edge_i = inner * smoothstep(rq - 0.07, rq - 0.015, r) * (1.0 - pod);
		float vein = (1.0 - smoothstep(0.0, 0.035, abs(f))) * outer * (1.0 - inner) * 0.6;
		float tip = smoothstep(rp * 0.55, rp * 0.92, r) * outer;
		c = mix(col.rgb * 0.82, hot.rgb, tip * 0.55);
		c = mix(c, hot.rgb, inner * 0.55);
		c = mix(c, deep.rgb, pod * 0.5);
		c = mix(c, ink.rgb, max(max(edge_o, edge_i), vein) * 0.9);
		float dots = pod * step(0.6, fract(q.x * 9.0) * fract(q.y * 9.0) * 4.0);
		c = mix(c, hot.rgb, dots * 0.6);
		a = outer * (fill + 0.55 * tip + 0.35 * inner) + max(edge_o, edge_i) * 0.9;
		a = clamp(a + flare * outer * 0.3, 0.0, 1.0);
	} else if (mode == 1) {
		// ---- 曼荼罗（地面阵）----
		vec2 q = rot(p, spin);
		float r = length(q);
		float ang = atan(q.y, q.x);
		float aa = fwidth(r) * 1.2 + 0.0015;
		float show = 1.0 - smoothstep(reveal - 0.02, reveal, r);
		float front = ring(r, reveal - 0.012, 0.012, aa) * step(reveal, 0.995);
		float lines = 0.0;
		lines = max(lines, ring(r, 0.965, 0.018, aa));
		lines = max(lines, ring(r, 0.915, 0.008, aa));
		lines = max(lines, ring(r, 0.635, 0.012, aa));
		lines = max(lines, ring(r, 0.595, 0.006, aa));
		lines = max(lines, ring(r, 0.32, 0.01, aa));
		lines = max(lines, ring(r, 0.14, 0.008, aa));
		// 梵文：0.66 ~ 0.88 之间一圈方块字（反着转）
		float ga = ang / TAU_ + 0.5 - spin * 0.08;
		float cell = floor(ga * 40.0);
		float cu = fract(ga * 40.0);
		float band = step(0.665, r) * step(r, 0.885);
		float rr = (r - 0.665) / 0.22;
		float row = floor(rr * 4.0);
		float ru = fract(rr * 4.0);
		float on = step(0.55, hash1(cell * 7.13 + row * 3.7));
		float blk = step(0.26, cu) * step(cu, 0.74) * step(0.24, ru) * step(ru, 0.76);
		float bar = step(0.16, cu) * step(cu, 0.84) * step(0.9, rr) * step(rr, 0.97);      // 字头一横（悉昙字的样子）
		float glyph = band * max(blk * on, bar);
		// 八道金刚杵辐（0.34 ~ 0.58）+ 杵头的菱形
		float sf = abs(fract(ang / TAU_ * 8.0 + 0.5) - 0.5) * (TAU_ * r / 8.0);
		float spoke = step(0.34, r) * step(r, 0.58) * (1.0 - smoothstep(0.012, 0.012 + aa * 2.0, sf));
		float dm = abs(r - 0.46) * 2.5 + sf * 3.5;
		float diamond = (1.0 - smoothstep(0.16, 0.16 + aa * 6.0, dm)) * step(0.34, r) * step(r, 0.58);
		float w = wan(q / 0.1) * step(r, 0.13);
		float gold = max(max(lines, glyph * 0.95), max(spoke, max(diamond, w)));
		// 金线外面压一层墨（亮地面上读得出）
		float inkl = max(ring(r, 0.965, 0.03, aa), ring(r, 0.635, 0.022, aa));
		c = mix(col.rgb, hot.rgb, front);
		c = mix(ink.rgb, c, clamp(gold + front, 0.0, 1.0));
		a = show * (fill * step(r, 0.98) + max(gold, inkl * 0.75)) + front * 0.9;
		a = clamp(a, 0.0, 1.0) * (1.0 + flare * 0.3);
	} else if (mode == 2) {
		// ---- 火光（火光背 / 佛光 / 火环）----
		vec2 q = vec2(p.x / max(aspect, 0.05), p.y);
		// 火焰光背是上头收尖的杏仁形：上半圈越往顶越窄（尖顶），下半圈照旧是圆
		float top = max(q.y, 0.0);
		q.x *= 1.0 + top * top * 1.4;
		float r = length(q);
		float ang = atan(q.y, q.x);
		float u = ang / TAU_ + 0.5;
		float d = r - ring_r;
		float n = texture(noise, vec2(u * 3.0, r * 0.9 - TIME * 0.9)).r;
		float n2 = texture(noise, vec2(u * 6.0 + 0.37, r * 1.6 - TIME * 1.7)).r;
		float up = 0.5 + 0.5 * clamp(q.y / max(r, 0.001), -1.0, 1.0);      // 火舌往上的那半圈窜得高
		float tongue = pow(abs(sin(u * 3.14159 * 11.0 + TIME * 2.0 + n * 2.0)), 3.0);      // 一根根火舌
		float h = (0.08 + 0.18 * n + 0.08 * n2 + 0.16 * tongue * n) * (0.7 + 0.7 * up) * (1.0 + flare * 0.6);
		float body = smoothstep(-0.07, 0.0, d) * (1.0 - smoothstep(h * 0.55, h, d));
		float k = clamp(d / max(h, 0.01), 0.0, 1.0);
		float outer_ink = smoothstep(h * 0.55, h * 0.8, d) * (1.0 - smoothstep(h * 0.85, h * 1.05, d));
		float core = (1.0 - smoothstep(0.0, 0.05, abs(d + 0.01))) * 0.9;
		float halo_in = (1.0 - smoothstep(ring_r * 0.7, ring_r, r)) * 0.05 * (1.0 - step(0.0, d));
		c = mix(hot.rgb, col.rgb, smoothstep(0.0, 0.35, k));
		c = mix(c, deep.rgb, smoothstep(0.35, 0.8, k));
		c = mix(c, ink.rgb, outer_ink);
		c = mix(c, hot.rgb, core);
		a = max(body * (0.95 - 0.25 * k), outer_ink * 0.9);
		a = max(a, core);
		a = max(a, halo_in);
		a = clamp(a * (1.0 + flare * 0.4), 0.0, 1.0);
	} else if (mode == 3) {
		c = col.rgb;
		a = 1.0;
		if (disc > 0.0) {
			// 2026-12-03：贴地压暗是一张方片，原来整片都压（斗法场的平地上看得见一块方的棕色），改成圆的、往外软掉
			float r = length(p);
			a = 1.0 - smoothstep(1.0 - 0.45 * disc, 1.0, r);
		}
	} else {
		// ---- 空间裂口 ----
		vec2 q = vec2(p.x / max(aspect * clamp(reveal, 0.02, 1.0), 0.01), p.y);
		float n = texture(noise, vec2(p.y * 0.8 + 0.31, TIME * 0.35)).r;
		float r = length(q) + (n - 0.5) * 0.35;
		float in_v = 1.0 - smoothstep(0.86, 0.9, r);
		float rim = (1.0 - smoothstep(0.04, 0.09, abs(r - 0.9)));
		float swirl = texture(noise, vec2(q.x * 0.3 + TIME * 0.2, q.y * 0.5 - TIME * 0.4)).r;
		c = mix(ink.rgb, deep.rgb, smoothstep(0.55, 0.9, swirl) * 0.6 * in_v);
		c = mix(c, hot.rgb, rim);
		a = max(in_v * 0.78, rim);
	}
	ALBEDO = c * v_col.rgb;
	ALPHA = clamp(a * alpha * v_col.a, 0.0, 1.0);
}
