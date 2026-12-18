shader_type spatial;
// 学院大厅两座斗法擂台的赛博圆环（2026-12-11，ac_arena_ring.gd 搭的网格）：
// 一座擂台一个网格，UV.x = 绕一圈走几格，UV.y = 带子宽度方向 0..1，UV2.x = 哪种带子，UV2.y = 转多快。网格不动，花样在里面转。
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 col : source_color = vec3(0.1, 0.8, 1.0);
uniform vec3 col2 : source_color = vec3(0.2, 0.4, 1.0);
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float hot = 0.0;          // 正在打：转快、变亮

varying flat vec2 st;

float box(float x, float a, float b) {
	float fw = max(fwidth(x), 1e-4);
	return smoothstep(a - fw, a + fw, x) * (1.0 - smoothstep(b - fw, b + fw, x));
}

float tick(float x, float a, float b) {
	// 一格里的一段；离远了化成平均亮度，不闪
	float fw = fwidth(x);
	float f = fract(x);
	float w = clamp(fw, 1e-4, 0.5);
	float v = smoothstep(a - w, a + w, f) * (1.0 - smoothstep(b - w, b + w, f));
	return mix(v, b - a, smoothstep(0.25, 0.7, fw));
}

void vertex() {
	st = UV2;
	if (UV2.x > 3.5) {
		// 升起来的一圈光：UV2.y = 错开的相位
		float t = fract(TIME * 0.16 + UV2.y);
		VERTEX.y += t * 17.0;
		VERTEX.xz *= 1.0 - 0.10 * t;
	}
}

void fragment() {
	vec2 uv = UV;
	float x = uv.x + TIME * st.y * (st.x > 3.5 ? 0.0 : 1.0);
	float y = uv.y;
	vec3 c = col;
	float a = 0.0;
	if (st.x < 0.5) {
		// 主环：两道亮边 + 斜箭头 + 半透明底
		float edge = box(y, 0.0, 0.07) + box(y, 0.93, 1.0);
		float ch = tick(x + abs(y - 0.5) * 0.55, 0.18, 0.46) * box(y, 0.2, 0.8);
		a = clamp(edge + ch + 0.34, 0.0, 1.0);
		c = mix(col, col2, step(0.5, fract(floor(x) * 0.25)) * 0.7);
		c = mix(c, vec3(1.0), edge * 0.22);
	} else if (st.x < 1.5) {
		// 刻度环：一格一根短线、四格一根长的
		float big = step(fract(floor(x) * 0.25), 0.1);
		float tk = tick(x, 0.30, 0.52) * step(0.45 - 0.45 * big, y);
		a = clamp(tk * 0.9 + box(y, 0.90, 1.0) + 0.20, 0.0, 1.0);
		c = mix(col2, col, big);
	} else if (st.x < 2.5) {
		// 实心细环：断开几截
		a = tick(x, 0.06, 0.88);
		c = mix(col, vec3(1.0), 0.08);
	} else if (st.x < 3.5) {
		// 六角格光幕：往上淡掉
		vec2 q = vec2(x, y * 3.0);
		float l = max(1.0 - tick(q.x, 0.04, 0.96), 1.0 - tick(q.y, 0.06, 0.94));
		a = (0.12 + 0.35 * l) * (1.0 - y) + box(y, 0.0, 0.05) * 0.9;
	} else {
		float t = fract(TIME * 0.16 + st.y);
		a = sin(t * 3.1416) * 0.75 * tick(uv.x, 0.04, 0.80);
		c = mix(col, vec3(1.0), 0.3);
	}
	float pulse = 0.88 + 0.12 * sin(TIME * (2.4 + 5.0 * hot));
	ALBEDO = c * (1.0 + 0.55 * night + 0.35 * hot);
	ALPHA = clamp(a * (0.92 + 0.08 * hot) * pulse, 0.0, 1.0);
}
