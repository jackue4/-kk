// 传承登场演出的大字（scripts/inherit/inherit_cine.gd，2026-11-30 化龙三期 §一）：毛笔一笔从上往下写出来 + 离场时化开。
// 用在一个字一个 Label 上：Label 的字色设成纯白、描边纯黑，这里按 COLOR.r 认出「字身 / 描边」再上色（字身 = 上白下品阶色的渐变，描边 = 墨）。
// VERTEX 是 Label 自己的本地坐标（不做 draw_set_transform），box = Label 的大小。不读屏幕、噪声查 cine_noise.png；颜色 uniform 都是 source_color。
shader_type canvas_item;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 fill_top : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform vec4 fill_bot : source_color = vec4(1.0, 0.76, 0.18, 1.0);
uniform vec4 line_col : source_color = vec4(0.03, 0.03, 0.04, 1.0);
uniform vec2 box = vec2(200.0, 200.0);
uniform float reveal = 1.0;      // 0 … 1：笔写到哪（从左上往下，偏竖）
uniform float vanish = 0.0;      // 0 … 1：化开（按噪声一块块淡掉，前沿一道品阶色的亮边）
uniform float glint = -1.0;      // 写完的那一下从上往下扫过的一道亮光（位置 0 … 1.3，< 0 = 不画）
uniform float seed = 0.0;

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 q = lp / max(box, vec2(1.0));
	float n = texture(noise_tex, q * 1.6 + vec2(seed, seed * 0.43)).r;
	// 笔锋：前沿带毛边，刚写到的那一截是湿墨（亮一点）
	float e = q.y * 0.82 + q.x * 0.18 + (n - 0.5) * 0.16;
	float front = reveal * 1.3 - 0.12;
	float m = 1.0 - smoothstep(front - 0.035, front + 0.015, e);
	float wet = smoothstep(front - 0.16, front - 0.01, e) * m;
	float k = clamp(COLOR.r, 0.0, 1.0);       // 字身 1 · 描边 0（中间是抗锯齿的过渡）
	vec3 fill = mix(fill_top.rgb, fill_bot.rgb, smoothstep(0.12, 0.92, q.y + (n - 0.5) * 0.12));
	vec3 rgb = mix(line_col.rgb, fill, k);
	rgb = mix(rgb, fill_top.rgb, wet * k * 0.55);
	if (glint > -0.5) {
		float g = 1.0 - smoothstep(0.0, 0.07, abs(q.y + q.x * 0.35 - glint));
		rgb = mix(rgb, vec3(1.0), g * k * 0.7);
	}
	// 化开：噪声大的地方先没；前沿一圈品阶色
	float vn = texture(noise_tex, q * 0.55 + vec2(0.31, seed)).r * 0.8 + n * 0.2;      // 成片地化开（分形噪声低频；值噪声会碎成一地墨点）
	float von = step(0.001, vanish);
	float vk = mix(1.0, 1.0 - smoothstep(vn - 0.05, vn + 0.02, vanish * 1.12), von);
	float vedge = (1.0 - smoothstep(0.0, 0.08, abs(vanish * 1.12 - vn))) * von;
	rgb = mix(rgb, fill_bot.rgb * 1.2, vedge * 0.8);
	COLOR = vec4(rgb, COLOR.a * m * vk);
}
