// 赤棘血池（2026-12-02，scripts/inherit/chiji_xuechi/cx_pulse.gd）：血怒的心跳屏幕层，只画在本机。
//   m 血怒（0 ~ 1，失去的气血比例）：屏幕边缘一圈两道硬边的暗红色带（外圈近黑的血、里圈暗红），中心 65% 不画；
//   beat 心跳（0 ~ 1，一下一胀）：色带往里轻轻鼓一下。边缘按角度查烘好的噪声参差着、慢慢爬（像血丝），不闪、不全屏。
// 不读屏幕、不现算噪声：手机档一样便宜。颜色 uniform 都是 source_color。
shader_type canvas_item;
render_mode unshaded;

uniform float m = 0.0;
uniform float beat = 0.0;
uniform float aspect = 1.7778;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_dark : source_color = vec4(0.12, 0.0, 0.02, 1.0);
uniform vec4 col_red : source_color = vec4(0.5, 0.02, 0.06, 1.0);
uniform vec4 col_line : source_color = vec4(0.95, 0.16, 0.2, 1.0);

void fragment() {
	vec2 q = UV - 0.5;
	q.x *= aspect;
	float maxd = 0.5 * sqrt(aspect * aspect + 1.0);
	float d = length(q) / maxd;
	float ang = atan(q.y, q.x) * 0.15915;
	float n = texture(noise_tex, vec2(ang * 5.0 + TIME * 0.01, 0.6 + TIME * 0.02)).r;
	float jag = (n - 0.5) * 0.16;
	float inner = 0.65 - 0.1 * m - 0.03 * beat;
	// 血怒小（m < 0.4）时色带往外退到角上（e 减掉一截）；m ≥ 0.4 才铺到 inner
	float e = d - inner - jag - (1.0 - min(m * 2.5, 1.0)) * 0.35;
	vec4 c = vec4(0.0);
	if (e > 0.0) {
		c = vec4(col_red.rgb, 0.08 + 0.3 * m);
		if (e > 0.12) {
			c = vec4(col_dark.rgb, 0.12 + 0.36 * m);
		}
		if (e < 0.01) {
			c = vec4(col_line.rgb, 0.2 + 0.25 * m);
		}
		c.a *= 1.0 + 0.25 * beat;
	}
	COLOR = c;
}
