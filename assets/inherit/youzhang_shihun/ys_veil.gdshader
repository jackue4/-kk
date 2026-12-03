// 幽瘴噬魂（2026-12-02，scripts/inherit/youzhang_shihun/ys_veil.gd）：只画在本机屏幕上的一层。
//   kb 遮眼（对手的本机、他在你的雾里）：屏幕边缘一圈三道硬边色带往里侵（亮品红细线 → 深紫 → 墨），中心 55%（瘴海 40%）不压；
//      边缘按角度查烘好的噪声参差着、慢慢爬（不闪、不全屏、慢变化）；kb 小的时候整圈往外退 —— 进雾是瘴气从四边慢慢围上来，出雾是退回去。
//   kh 猎手（你自己在自己的雾里）：整屏很淡的一层品红紫 + 四角一道细暗边。
// 不读屏幕、不现算噪声（cine_noise 查表两次）：手机档一样便宜。颜色 uniform 都是 source_color（两档渲染器一样）。
shader_type canvas_item;
render_mode unshaded;

uniform float kb = 0.0;
uniform float kh = 0.0;
uniform float heavy = 0.0;
uniform float aspect = 1.7778;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_ink : source_color = vec4(0.05, 0.0, 0.07, 1.0);
uniform vec4 col_deep : source_color = vec4(0.27, 0.05, 0.33, 1.0);
uniform vec4 col_line : source_color = vec4(0.84, 0.28, 0.92, 1.0);
uniform vec4 col_hunt : source_color = vec4(0.75, 0.18, 0.82, 1.0);

void fragment() {
	vec2 q = UV - 0.5;
	q.x *= aspect;
	float maxd = 0.5 * sqrt(aspect * aspect + 1.0);
	float d = length(q) / maxd;
	float ang = atan(q.y, q.x) * 0.15915;
	float n = texture(noise_tex, vec2(ang * 4.0 + TIME * 0.015, TIME * 0.03)).r;
	float n2 = texture(noise_tex, vec2(ang * 11.0 - TIME * 0.025, 0.37 + TIME * 0.02)).b;
	float jag = (n - 0.5) * 0.18 + (n2 - 0.5) * 0.08;
	float inner = mix(0.55, 0.4, heavy);
	float e = d - inner - jag - (1.0 - kb) * 0.4;      // kb 小 = 整圈往外退（e 减一截）；kb = 1 铺到 inner
	vec4 c = vec4(0.0);
	if (e > 0.0) {
		c = vec4(col_deep.rgb, 0.44);
		if (e > 0.14) {
			c = vec4(col_ink.rgb, 0.68);
		}
		if (e < 0.014) {
			c = vec4(col_line.rgb, 0.6);
		}
		c.a *= clamp(kb * 1.4, 0.0, 1.0) * mix(1.0, 1.15, heavy);
	}
	vec4 h = vec4(col_hunt.rgb, kh * 0.06);
	if (d > 0.88 + jag * 0.4) {
		h = vec4(col_deep.rgb, kh * 0.26);
	}
	COLOR = c.a > 0.001 ? c : h;
}
