shader_type spatial;
// 超能飞行 · 音爆的水汽锥（2026-12-15 FL-04，scripts/flight/fl_fx.gd 的 puff）。
// 负责人：「超高速飞行的时候也缺少音爆的表现」。突破音障那一下，腰上炸开一圈凝结出来的白汽（战斗机过音速时身后那个白色的锥），
// 往后张开、被甩在身后、一边散成絮。画在抛物面壳上（UV.y = 0 前沿 → 1 后沿，UV.x 绕一圈）：
//   · 前沿一道细亮的唇（汽是从这条线上凝出来的）；
//   · 唇后面一层薄汽，被软云噪声调着厚薄，越往后越稀；
//   · age 0 → 1：从后沿和薄的地方开始一块块蚀掉，最后只剩唇上几段。
// 预乘混合：密的地方近白、略挡住背后，薄的地方偏一点冷灰 —— 亮天空 / 白地面上也读得出体积。不读屏幕。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // R 软云 G 细胞 B 丝絮（assets/nova_fx）
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);          // 段位色（只带一点）
uniform float age = 0.0;
uniform float power = 1.0;
uniform float seed = 0.0;
uniform float near_a = 3.0;
uniform float near_b = 9.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float fres = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	// 绕一圈用整数倍频：接缝处连续
	float cloud = texture(nz_a, vec2(u * 3.0 + seed, v * 1.1 - age * 0.5 + seed)).r;
	float cell = texture(nz_a, vec2(u * 5.0 - seed, v * 1.9 + age * 0.3)).g;
	float silk = texture(nz_a, vec2(u * 2.0 + seed * 1.7, v * 0.5 - age * 0.9)).b;
	float q = (v - 0.13) / 0.03;
	float lip = exp(-q * q) * (0.6 + 0.4 * silk);
	float body = smoothstep(0.1, 0.17, v) * (1.0 - smoothstep(0.3, 0.95, v));
	// 顺着气流拉出来的细丝（u 方向密、v 方向长）：汽不是一张匀的膜，是一缕一缕的
	float wisp = texture(nz_a, vec2(u * 9.0 + seed * 3.1, v * 0.35 - age * 0.6)).b;
	float dens = body * (0.12 + 0.95 * cloud * (0.35 + silk) + 0.5 * wisp * wisp);
	dens -= age * age * (0.55 + 0.9 * cell) + smoothstep(0.35, 1.0, v) * age * 0.8;
	dens = clamp(dens, 0.0, 1.0);
	float rim = lip * (1.0 - age) * (1.0 - age * (0.4 + 0.6 * cell));
	float soft = 0.3 + 0.7 * fres;
	float k = power * soft * smoothstep(near_a, near_b, length(VERTEX)) * smoothstep(0.0, 0.08, age + 0.04);
	vec3 thin_c = mix(vec3(0.72, 0.8, 0.94), tint, 0.25);
	vec3 thick_c = mix(vec3(1.0), tint, 0.12);
	vec3 col = mix(thin_c, thick_c, clamp(dens * 1.4 + rim, 0.0, 1.0));
	float a = clamp(dens * 0.6 + rim * 0.75, 0.0, 0.9) * k;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	a *= 1.1;
#endif
	ALBEDO = col * a;
	ALPHA = a * 0.8;
}
