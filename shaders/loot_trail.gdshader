shader_type spatial;
// 拾取光团的拖尾（scripts/loot_orb.gd 每帧重搭的一条丝带：顺着光团飞过的弧线，UV.x 0 头 → 1 尾，UV.y 横向 0~1）。
// 原来是一张沿速度方向拉直的针形面片（拐弯时是一根硬直的针）；现在丝带跟着弧线弯，里面：
//   一根越往后越细的亮芯 + 贴着它、顺着丝带流的品阶色柔光 + 尾巴上被噪声撕开的丝絮 + 落在后面的几颗星点。
// 顶点已经是世界坐标（节点摆在原点）。预乘混合。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform vec4 c_core : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform vec4 c_deep : source_color = vec4(0.95, 0.5, 0.12, 1.0);
uniform float power = 1.0;
uniform float seed = 0.0;

void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);      // 插值出来可能略过 1：下面的 pow 吃到负数会出 NaN（开泛光时糊成一团白）
	float c = abs(UV.y - 0.5) * 2.0;
	float t = TIME;
	float px = fwidth(c) + 1e-5;
	float taper = (1.0 - u) * sqrt(1.0 - u);
	float flow = texture(nz_b, vec2(u * 0.55 - t * 0.9 + seed, UV.y * 0.6 + seed)).r;
	float silk = texture(nz_a, vec2(u * 0.9 + seed, UV.y * 0.8 - t * 0.2)).b;
	float wc = max(0.06 * taper + 0.008, px * 0.75);
	float core = exp(-(c * c) / (wc * wc)) * taper;
	float wg = 0.36 * taper + 0.05;
	float glow = exp(-(c * c) / (wg * wg)) * (0.3 + 1.0 * flow) * (0.25 + 0.75 * taper);
	// 尾巴撕成丝絮
	float fray = clamp((1.0 - u) * 1.9 - u * silk * 1.7, 0.0, 1.0);
	float st = texture(nz_b, vec2(u * 1.3 + seed * 3.0, UV.y * 0.7 + seed)).a;
	float dust = st * smoothstep(0.05, 0.3, u) * (1.0 - u) * 1.6 * (1.0 - c);
	float head = smoothstep(0.0, 0.06, u);      // 头上接光团：别在光团前面露出一截方头
	vec3 col = c_deep.rgb * glow * 0.2
			+ c_body.rgb * glow * 0.6
			+ c_hot.rgb * (core * 0.5 + dust)
			+ c_core.rgb * core * 0.55;
	float kk = power * fray * head * smoothstep(1.0, 0.8, c);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	kk *= 1.12;
#endif
	ALBEDO = col * kk;
	ALPHA = clamp((core * 0.6 + glow * 0.25) * kk, 0.0, 0.85);
}
