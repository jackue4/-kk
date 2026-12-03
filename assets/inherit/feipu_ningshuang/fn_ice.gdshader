// 飞瀑凝霜的冰面 —— 动漫渲染（2026-12-02 第二版，用户：「游戏特效尽量统一风格，用动漫渲染风去做」）。
// 冰块 / 冰刺 / 冻住的冰壳已经复用法诀的（scripts/fajue/fj_fx.gd）；这里只剩贴地的冰：冰道、冰河纪冻住的冰面、觉醒时冻住的腰间冰环。
// 硬色阶：冰青面 + 一块块白霜（按格子硬切，不是渐变）+ 发白的冰裂纹（硬线）+ 两边一档冰川蓝 + 最外一刀墨线（锯齿）。
// alpha 只有 0 / 1（ALPHA_SCISSOR）；age 0 → 1 一块块碎掉。flat 1 = 贴地带子（UV.y 横跨）；0 = 立体件（看轮廓，留着兼容）。颜色都是 source_color。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_frost : source_color = vec3(0.92, 0.97, 1.0);
uniform vec3 col_ice : source_color = vec3(0.45, 0.78, 0.95);
uniform vec3 col_deep : source_color = vec3(0.06, 0.22, 0.45);
uniform vec3 col_ink : source_color = vec3(0.01, 0.05, 0.10);
uniform float alpha = 1.0;
uniform float flat_mode = 0.0;
uniform float crack = 0.3;
uniform float age = 0.0;
uniform float body_a = 0.82;
uniform float seed = 0.0;
uniform float scale_m = 1.0;
uniform float tint = 0.45;          // 白霜块占多少（越大冰青越多）

varying vec3 lp;

void vertex() {
	lp = VERTEX * scale_m;
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453);
}

// 冰裂纹：格子里每格一条斜的折线，到线的距离
float cracks(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	float best = 1.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			float hv = h2(c + o);
			vec2 a = o + vec2(hv, fract(hv * 7.3));
			vec2 b = a + vec2(cos(hv * 6.28), sin(hv * 6.28)) * 1.1;
			vec2 pa = f - a;
			vec2 ba = b - a;
			float t = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
			best = min(best, length(pa - ba * t));
		}
	}
	return best;
}

void fragment() {
	vec2 q = flat_mode > 0.5 ? vec2(UV.x * 0.8, UV.y * 2.2) : vec2(lp.x + lp.z * 0.7, lp.y + lp.z * 0.3) * 1.3;
	float cr = step(cracks(q), 0.03 + 0.02 * crack);
	float patch = step(tint, h2(floor(q * vec2(1.6, 1.0))));     // 一块块白霜（硬切）
	vec3 col = mix(col_ice, col_frost, patch);
	float a = 1.0;
	if (flat_mode > 0.5) {
		float j = 0.04 * sin(UV.x * 5.0 + seed) + 0.03 * sin(UV.x * 13.0 - seed);
		float e = abs(UV.y - 0.5) * 2.0 + j;
		col = mix(col, col_deep, step(0.66, e));
		col = mix(col, vec3(1.0), cr * step(e, 0.66));
		col = mix(col, col_ink, step(0.86, e));
		a = step(e, 0.97);
		float jt = 0.03 * sin(UV.y * 17.0 + seed);
		a *= step(0.03 + jt, UV2.x) * step(UV2.x, 0.97 - jt);
	} else {
		float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		float sil = 1.0 - nv;
		col = mix(col, col_deep, step(0.55, sil));
		col = mix(col, col_ink, step(0.85, sil));
		col = mix(col, vec3(1.0), cr * step(sil, 0.55));
	}
	float chunk = h2(floor(q * 1.3)) * 0.8 + 0.2 * (0.5 + 0.5 * sin(q.x * 3.0 + q.y * 5.0));
	a *= step(age * 1.02, chunk);
	ALBEDO = col;
	ALPHA = a * step(0.01, alpha) * step(0.01, body_a);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
