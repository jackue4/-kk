// 传承登场演出的题字底（scripts/inherit/inherit_cine.gd，2026-11-30 化龙三期 §一）：一笔竖着刷下来的浓墨 ——
// 起笔一按（圆头、最宽）、行笔略斜略有起伏、收笔飞白（干笔的丝一条条拉开），笔边墨积得更浓、外沿一线品阶色、墨里零星金粉；
// reveal 从上往下刷出来，vanish 按噪声化开。画在一个 ColorRect 上（UV 0 … 1）。
// 不读屏幕、不现算噪声（查 res://fx/cine/cine_noise.png：R / B 分形、G 值噪声）；颜色 uniform 都是 source_color。
shader_type canvas_item;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 ink : source_color = vec4(0.035, 0.032, 0.045, 1.0);
uniform vec4 rim : source_color = vec4(1.0, 0.76, 0.18, 1.0);
uniform float ink_a = 0.88;
uniform float reveal = 1.0;     // 0 … 1：刷到哪
uniform float vanish = 0.0;     // 0 … 1：化开
uniform float seed = 0.0;
uniform float aspect = 0.35;    // 宽 / 高（噪声按像素比例取，别拉成长条）

void fragment() {
	vec2 uv = UV;
	float y = uv.y;
	vec2 nq = vec2(uv.x * aspect, y);
	float n1 = texture(noise_tex, nq * 1.2 + vec2(seed, seed * 0.37)).r;
	float n3 = texture(noise_tex, nq * 3.6 + vec2(seed * 0.61, 0.3)).r;
	float n4 = texture(noise_tex, vec2(uv.x * 0.5 + seed * 0.2, y * 2.6 + seed)).r;
	// 中线：略往左下斜、带一点起伏；宽度：起笔一按最宽，往下收，收笔细成飞白
	float cx = 0.5 + (y - 0.5) * -0.07 + 0.022 * sin(y * 5.0 + seed * 3.0) + (n1 - 0.5) * 0.04;
	float press = smoothstep(0.0, 0.12, y);
	float tail = 1.0 - smoothstep(0.5, 1.02, y);
	float w = 0.46 * mix(0.66, 1.0, press) * mix(0.2, 1.0, tail) * (0.95 + 0.05 * sin(y * 2.3 + seed));
	float adx = abs(uv.x - cx) / max(w, 0.001);      // 0 中线 … 1 笔边
	float ragged = (n3 - 0.5) * 0.26 + (n4 - 0.5) * 0.16;
	float body = 1.0 - smoothstep(0.8, 1.0, adx + ragged);
	// 圆头：起笔那一截按椭圆收
	body *= smoothstep(0.0, 0.055, y - 0.06 * adx * adx + (n3 - 0.5) * 0.025);
	// 笔毛的丝：顺着行笔方向的一条条（x 方向密、y 方向几乎不变），越往下、越靠笔边越干、丝越开
	float br = texture(noise_tex, vec2(uv.x * 1.9 + seed * 0.7, y * 0.05 + seed * 0.3)).b;
	float dry = clamp(smoothstep(0.4, 0.98, y) + smoothstep(0.58, 1.0, adx) * 0.55, 0.0, 1.0);
	float gaps = smoothstep(0.36 + 0.26 * dry, 0.47 + 0.3 * dry, br);
	body *= mix(1.0 - 0.2 * (1.0 - gaps), gaps, dry);
	// 刷出来：前沿毛糙
	float fr = reveal * 1.14;
	body *= 1.0 - smoothstep(fr - 0.06, fr, y + (n1 - 0.5) * 0.07);
	// 化开
	float vn = texture(noise_tex, nq * 0.6 + vec2(0.7, seed)).r * 0.8 + n3 * 0.2;      // 成片地化开（分形噪声低频）
	float von = step(0.001, vanish);
	body *= mix(1.0, 1.0 - smoothstep(vn - 0.06, vn + 0.02, vanish * 1.1), von);
	// 墨色：浓淡不匀、笔边积墨更浓；外沿一线品阶色；零星金粉
	vec3 col = ink.rgb * (0.7 + 0.6 * n1) * mix(1.0, 0.55, smoothstep(0.55, 0.85, adx + ragged * 0.5));
	float edge = smoothstep(0.78, 0.97, adx + ragged * 0.7);
	col = mix(col, rim.rgb * 0.9, edge * 0.55);
	float fleck = smoothstep(0.86, 0.95, texture(noise_tex, nq * 7.0 + vec2(seed * 1.3, 0.5)).g) * (1.0 - dry);
	col = mix(col, rim.rgb * 1.15, fleck * 0.6);
	float a = clamp(body, 0.0, 1.0) * ink_a * mix(0.92, 1.0, smoothstep(0.3, 0.8, adx));
	COLOR = vec4(col, a);
}
