shader_type spatial;
// 撤离传送阵阵面外圈升起来的一圈矮光幕（scripts/extract_fx.gd；2026-12-14 负责人：「传送阵的光效也同步优化」）。
// 一截开口圆筒（半径 1、高 0~1，UV.x 绕一圈、UV.y 下 → 上）：贴地最亮、往上很快淡掉；
// 幕上是一道道往上走的细光丝（两层一快一慢）+ 零星往上飘的星点；顶上按噪声散开，不是齐齐一刀。
// 正对着看很淡（看得见阵里的人），筒的两侧边缘（掠着看）亮一些 —— 交代出「一圈」的体积。预乘混合，几乎是加色。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform vec4 c_hot : source_color = vec4(0.8, 1.0, 1.0, 1.0);
uniform vec4 c_body : source_color = vec4(0.4, 0.95, 1.0, 1.0);
uniform vec4 c_deep : source_color = vec4(0.2, 0.6, 1.0, 1.0);
uniform float power = 1.0;
uniform float urep = 10.0;         // 光丝绕一圈重复几次（整数：接缝处对得上）
uniform float motes = 1.0;

varying float v_phase;
varying float v_near;

void vertex() {
	v_phase = fract(MODEL_MATRIX[3].x * 0.173 + MODEL_MATRIX[3].z * 0.311) * 6.2832;
	// 镜头贴着幕的时候淡掉（人站在阵里往外看、镜头正好卡在幕上）
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_near = smoothstep(1.0, 4.0, length(INV_VIEW_MATRIX[3].xyz - wp));
}

void fragment() {
	float v = UV.y;
	float u = UV.x;
	float t = TIME;
	float f = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float graze = 1.0 - f;

	// 往上走的光丝：贴图的 U 方向沿着幕的高度
	float s1 = texture(nz_b, vec2(v * 0.55 - t * 0.2 + v_phase, u * urep)).r;
	float s2 = texture(nz_b, vec2(v * 0.3 - t * 0.33, u * urep * 0.5 + 0.41)).r;
	float silk = texture(nz_a, vec2(u * urep * 0.5, v * 0.6 - t * 0.14)).b;
	float streak = s1 * (0.4 + s2) * 1.5 + silk * silk * 0.8;

	// 高度：贴地亮，往上很快淡；顶上按噪声散开
	float fall = (1.0 - v);
	float body = fall * fall * fall;
	float top = clamp(fall * 2.2 - (1.0 - fall) * silk * 1.6, 0.0, 1.0);
	float foot = smoothstep(0.0, 0.03, v);

	float dust = 0.0;
	if (motes > 0.0) {
		float st = texture(nz_b, vec2(u * urep * 0.6 + v_phase, v * 1.1 - t * 0.16)).a;
		float tw = texture(nz_a, vec2(u * urep * 0.4 + t * 0.03, v * 0.7 - t * 0.09)).r;
		dust = st * smoothstep(0.36, 0.7, tw) * (0.25 + 0.75 * fall) * motes * 1.5;
	}

	float veil = body * (0.16 + 0.5 * streak) * (0.45 + 1.1 * graze * graze);
	float lip = exp(-v * 26.0) * 0.5;      // 贴地一道亮边，接住阵面的外圈
	vec3 col = c_deep.rgb * body * 0.1
			+ c_body.rgb * (veil + lip * 0.6)
			+ c_hot.rgb * (dust + lip * 0.4 + body * streak * streak * 0.12);
	float k = power * top * foot * v_near * (0.92 + 0.08 * sin(t * 1.7 + v_phase));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	k *= 1.12;
#endif
	ALBEDO = col * k;
	ALPHA = clamp((veil * 0.35 + lip * 0.3) * k, 0.0, 0.6);
}
