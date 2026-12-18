// 外描边（反向外壳）：屏幕上粗细基本不变，近了不糊、远了不断。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 col : source_color = vec4(0.05, 0.035, 0.07, 1.0);
uniform sampler2D tex : source_color, filter_linear_mipmap, hint_default_black;      // 描边用本处颜色压暗：鬃毛、毛领是开口的片，纯黑会从背面露出一块块黑洞
uniform float px = 1.7;
uniform float max_w = 0.012;
uniform float dissolve = 0.0;

void vertex() {
	vec4 cp = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	float w = min(px * cp.w / (VIEWPORT_SIZE.y * 0.5 * abs(PROJECTION_MATRIX[1][1])), max_w);
	VERTEX += NORMAL * w;
}

void fragment() {
	if (dissolve > 0.02) {
		discard;
	}
	ALBEDO = col.rgb + texture(tex, UV).rgb * 0.16;
}
