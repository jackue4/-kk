// 黑白漫画冲击帧（全屏，canvas_item，挂在最上层 CanvasLayer 的全屏 ColorRect 上）：
// 白纸、黑线稿（亮度边缘）、暗部涂黑、中间调 45° 网点，再压一圈朝焦点收拢的集中线；invert = 1 整张反白（黑底白线）。
// 只给「过场级」时刻（觉醒 / 终结技 / 大招对撞那一下）开 0.15~0.3 秒，整段最多两次明暗翻转。
// 普通出招 / 命中别用：连段里每下都整屏闪 = 晃眼（这条是被打回过的）。
// dim：大招蓄势那半秒四周压暗、中间留着（不用整屏 2D 压暗）。bars：上下电影黑边。
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float k = 0.0;            // 0 原画面 … 1 整屏漫画帧
uniform float invert = 0.0;
uniform vec2 center = vec2(0.5, 0.5);   // 集中线焦点（屏幕 0~1）
uniform float lines = 0.0;        // 集中线多少 / 粗细 0~1
uniform float tone = 1.0;         // 网点 0~1
uniform float seed = 0.0;
uniform float aspect = 1.78;
uniform float bars = 0.0;
uniform float hole = 0.2;         // 集中线中间空出来的半径（按屏高）
uniform float dim = 0.0;
uniform vec3 dim_tint : source_color = vec3(1.0, 0.1, 0.08);

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

float hash1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 src = texture(screen_tex, uv).rgb;
	vec3 col = src;
	if (k > 0.001) {
		float l0 = lum(src);
		float w = 1.6;
		float lx = lum(texture(screen_tex, uv + vec2(px.x * w, 0.0)).rgb) - lum(texture(screen_tex, uv - vec2(px.x * w, 0.0)).rgb);
		float ly = lum(texture(screen_tex, uv + vec2(0.0, px.y * w)).rgb) - lum(texture(screen_tex, uv - vec2(0.0, px.y * w)).rgb);
		float edge = smoothstep(0.05, 0.14, length(vec2(lx, ly)));
		float ink = smoothstep(0.26, 0.18, l0);
		float dot_px = max(4.0, 1.0 / px.y / 150.0);
		vec2 q = mat2(vec2(0.7071, -0.7071), vec2(0.7071, 0.7071)) * (FRAGCOORD.xy / dot_px);
		float rad = 0.54 * smoothstep(0.66, 0.24, l0) * tone;
		float dots = (1.0 - smoothstep(rad - 0.07, rad + 0.07, length(fract(q) - 0.5))) * step(0.001, rad);
		float v = 1.0 - max(max(ink, dots), edge);
		if (lines > 0.001) {
			vec2 d = vec2((uv.x - center.x) * aspect, uv.y - center.y);
			float rr = length(d);
			float a = atan(d.y, d.x) / 6.28318 + 0.5;
			float n = 110.0;
			float seg = floor(a * n);
			float h1 = hash1(seg + seed * 17.0);
			float h2 = hash1(seg * 1.7 + 3.1 + seed * 5.0);
			float fa = abs(fract(a * n) - 0.5);
			float start = hole + 0.42 * h2 * (1.0 - 0.6 * lines);
			float wid = (0.5 - 0.4 * h1) * smoothstep(start, start + 0.3, rr);
			float line = step(1.0 - 0.72 * lines, h1) * step(start, rr) * (1.0 - smoothstep(wid * 0.75, wid, fa));
			v = min(v, 1.0 - line);
		}
		v = mix(v, 1.0 - v, invert);
		col = mix(src, vec3(v), k);
	}
	if (dim > 0.001 && k < 0.999) {
		float vr = length(vec2((uv.x - 0.5) * aspect, uv.y - 0.5));
		float vg = smoothstep(0.12, 0.85, vr);
		vec3 dark = col * mix(vec3(0.6), dim_tint * 0.35 + 0.04, 0.5 + 0.5 * vg) * (1.0 - 0.55 * vg);
		col = mix(col, dark, dim * (1.0 - k));
	}
	if (bars > 0.001) {
		col = mix(col, vec3(0.0), clamp(step(uv.y, bars) + step(1.0 - bars, uv.y), 0.0, 1.0));
	}
	COLOR = vec4(col, 1.0);
}
