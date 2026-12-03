// 流霞缚仙绫的绫带（2026-12-02，凡阶 · 宝；设计 _tasks/inherit/liuxia_fuxianling/DESIGN.md 第七节）：常驻飞天绫、绫鞭、缚仙索、流霞旋、飞天绫舞、天女散花、缚的绫圈全用它。
// 动漫渲染（同一天用户对飞瀑凝霜的要求「用动漫渲染的方式」，这一批统一）：硬色阶赛璐璐、alpha 只有 0 / 1（ALPHA_SCISSOR，不透明队列），散的时候一块块剥落；
// 不做半透明薄膜：正面兰紫（暗 / 本色 / 亮三档硬切，按绸子的褶起伏）、两边一道桃红边、最外一刀墨线；身上几道顺着绫带往尖上跑的亮线，尖端提亮。
// UV.x = 沿绫带的长度（米），UV.y 0 → 1 横跨；UV2.x = 沿整条 0（根）→ 1（尖）。glow = 整条多亮（飞得越快越亮）；age 0 → 1 从根往尖剥落。
// 颜色都是 source_color（网页兼容渲染器一样）；不读屏幕、不采噪声。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_hi : source_color = vec3(1.0, 0.86, 0.95);
uniform vec3 col_mid : source_color = vec3(0.78, 0.42, 0.92);
uniform vec3 col_lo : source_color = vec3(0.36, 0.12, 0.5);
uniform vec3 col_edge : source_color = vec3(1.0, 0.66, 0.58);
uniform vec3 col_ink : source_color = vec3(0.08, 0.01, 0.10);
uniform float alpha = 1.0;
uniform float flow = 2.5;
uniform float glow = 0.0;
uniform float age = 0.0;
uniform float seed = 0.0;
uniform float body_a = 1.0;

float h1(float n) {
	return fract(sin(n * 63.7 + seed * 17.3) * 43758.5453);
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 2.3) * 43758.5453);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = UV2.x;
	float e = abs(v - 0.5) * 2.0;
	// 绸子的褶：沿长度起伏的明暗，三档硬切
	float fold = 0.5 + 0.32 * sin(u * 2.6 + seed * 3.0 - TIME * flow * 0.6) + 0.18 * sin(u * 6.1 + v * 2.0 + seed) - 0.25 * e;
	vec3 col = fold < 0.33 ? col_lo : (fold < 0.78 ? col_mid : col_hi);
	// 顺着绫带往尖上跑的亮线（硬边）
	float lane = floor(v * 4.0);
	float hl = h1(lane);
	float fv = fract(v * 4.0);
	float on_lane = step(0.42, fv) * step(fv, 0.58);
	float run = fract(u * (0.12 + 0.08 * hl) - TIME * flow * (0.3 + 0.15 * hl) + hl * 7.0);
	float dash = step(run, 0.25 + 0.2 * h1(lane + 2.0) + 0.25 * glow);
	col = mix(col, col_hi, on_lane * dash * step(hl, 0.7));
	// 尖端提亮一截
	col = mix(col, col_hi, step(0.9, t) * step(e, 0.6));
	// 两边：桃红边 + 最外墨线（锯齿一点点，像撕开的绸边）
	float j = 0.04 * sin(u * 9.0 + seed * 4.0) + 0.03 * sin(u * 23.0 - seed);
	float fe = e + j;
	col = mix(col, col_edge, step(0.64, fe));
	col = mix(col, col_ink, step(0.86, fe));
	float a = step(fe, 0.98);
	// 根 / 尖切口
	a *= step(0.02, t) * step(t, 0.995);
	// 剥落：从根往尖、一块一块
	float chunk = h2(floor(vec2(u * 2.5, v * 3.0))) * 0.35;
	a *= step(age * 1.35, t + chunk);
	ALBEDO = col;
	ALPHA = a * step(0.01, alpha) * step(0.01, body_a);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
