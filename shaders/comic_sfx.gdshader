// 漫画拟声字（scripts/comic_sfx.gd，2026-12-09 用户给的「BUMP!」参考图）：脚本用记号色画，这里换成真颜色 ——
//   品红 (1,0,1) = 字的填色：上黄下橙的竖向渐变，下半截叠深橙网点（越往下网点越大）
//   青 (0,1,1)   = 网点区：顶点 alpha = 网点大小（中心大、往外变小），画成橙色圆点
//   其它颜色原样画。整体淡出走 fade（不能用 modulate：会把记号色改掉）。
// 位置用 MODEL_MATRIX × VERTEX（含 draw_set_transform），和脚本传进来的 y0 / y1 是同一套画布坐标。
shader_type canvas_item;

uniform float fade = 1.0;
uniform float y0 = 0.0;          // 字顶（画布坐标）
uniform float y1 = 100.0;        // 字底
uniform float dot_px = 9.0;      // 网点间距（画布像素）
uniform vec4 fill_top : source_color = vec4(1.0, 0.97, 0.42, 1.0);
uniform vec4 fill_mid : source_color = vec4(1.0, 0.8, 0.16, 1.0);
uniform vec4 fill_bot : source_color = vec4(1.0, 0.46, 0.05, 1.0);
uniform vec4 dot_fill : source_color = vec4(0.93, 0.3, 0.04, 1.0);
uniform vec4 dot_field : source_color = vec4(1.0, 0.56, 0.1, 1.0);

varying vec2 cp;

void vertex() {
	cp = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float dots(vec2 p, float rad) {
	// 45° 斜排的网点
	vec2 q = vec2(p.x + p.y, p.y - p.x) * 0.7071 / dot_px;
	vec2 f = fract(q) - 0.5;
	float aa = 0.08;
	return 1.0 - smoothstep(rad - aa, rad + aa, length(f));
}

void fragment() {
	vec4 c = COLOR;
	if (c.r > 0.98 && c.g < 0.02 && c.b > 0.98) {
		float k = clamp((cp.y - y0) / max(y1 - y0, 1.0), 0.0, 1.0);
		vec3 g = k < 0.45 ? mix(fill_top.rgb, fill_mid.rgb, k / 0.45) : mix(fill_mid.rgb, fill_bot.rgb, (k - 0.45) / 0.55);
		float rad = 0.42 * smoothstep(0.4, 1.0, k);
		g = mix(g, dot_fill.rgb, dots(cp, rad) * 0.8);
		c.rgb = g;
	} else if (c.r < 0.02 && c.g > 0.98 && c.b > 0.98) {
		float rad = 0.5 * c.a;
		c = vec4(dot_field.rgb, dots(cp, rad) * step(0.02, c.a));
	}
	c.a *= fade;
	COLOR = c;
}
