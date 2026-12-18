shader_type spatial;
// 超能飞行 · 流光拖尾（2026-12-15 FL-04，scripts/flight/fl_fx.gd 每帧重搭的一条朝镜头的带子）。
// 负责人：「飞行的拖尾特效跟前面的大气冲破的特效太浓了……看一下掉落物的拖尾特效怎么做的……不要这么厚重的漫画风，要更加细腻的光线」。
// 原来用 fly_trail.gdshader：一条硬边实心色带（白芯 / 焰色 / 墨边）。现在照掉落物拖尾（loot_trail.gdshader）的画法，一层层叠出来：
//   · 芯：一根针一样的细线，越往后越细，只有最芯上一丝近白；
//   · 内光：贴着芯的一层段位色，被顺着带子流的长条纹调着亮度（看得出光在往后走）；
//   · 外晕：很淡、深一档的颜色，交代体积；
//   · 丝：绕着芯往后甩的一到三股发丝细线（越热越多），转到背面暗下去、断断续续；
//   · 尘：落在后面的星点 —— 按「飞过的路」定位（travel），是留在原地慢慢灭的，不跟着人跑；
//   · 收：尾巴被噪声撕成丝絮，不是一刀切。
// UV.x = 0 头 → 1 尾，UV.y 横向 0 ~ 1；顶点是世界坐标；顶点色的 A = 离镜头太近时淡掉多少。预乘混合：亮地面 / 晴天下颜色不被冲成一条白线。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // R 软云 G 细胞 B 丝絮 A 细颗粒（assets/nova_fx）
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;   // R 长条纹 G 火舌 B 裂纹 A 星点
uniform vec4 c_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_hot : source_color = vec4(0.86, 0.93, 1.0, 1.0);
uniform vec4 c_body : source_color = vec4(0.62, 0.76, 0.95, 1.0);
uniform vec4 c_deep : source_color = vec4(0.4, 0.55, 0.85, 1.0);
uniform float width = 1.6;       // 带子宽（米）：芯只有一两厘米，其余是外晕和丝要的地方
uniform float len = 12.0;        // 带子长（米）
uniform float thick = 1.0;       // 整体粗细（镜头拉远时略放粗；不是越高段位越粗）
uniform float power = 1.0;
uniform float strands = 1.0;     // 绕芯的细丝几股（0 ~ 3）
uniform float motes = 1.0;       // 落在后面的星点多少
uniform float travel = 0.0;      // 头一共飞过多远（米，脚本里按 400 米回卷）
uniform float seed = 0.0;

float ft_line(float d, float w) {
	float q = d / w;
	return exp(-q * q);
}

void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);      // 插值出来可能略过 1：下面的 sqrt 吃到负数会出 NaN
	float x = (UV.y - 0.5) * width / thick;
	float ax = abs(x);
	float s = u * len / thick;            // 离头多远（米，折回标准粗细）
	float w = (travel - u * len) / thick; // 这一点在「飞过的路」上的位置：留在原地的东西用它
	float t = TIME;
	float px = fwidth(x) + 1e-5;
	float fine = smoothstep(0.1, 0.03, px);      // 细碎的东西离远了收掉，不留一片闪烁的噪点
	float taper = (1.0 - u) * sqrt(1.0 - u);

	float flow = texture(nz_b, vec2(s * 0.07 - t * 1.3 + seed, x * 0.5 + 0.5)).r;
	float flow2 = texture(nz_b, vec2(s * 0.04 - t * 0.7 + seed * 1.7, x * 0.3 + 0.23)).r;
	float silk = texture(nz_a, vec2(w * 0.11 + seed, x * 0.7 + 0.5)).b;

	// 芯
	float w0 = 0.011 + 0.028 * taper;
	float wc = max(w0, px * 0.75);
	float core = ft_line(ax, wc) * mix(1.0, w0 / wc, 0.55) * taper * (0.8 + 0.3 * flow);

	// 内光 / 外晕
	float wi = 0.04 + 0.075 * taper;
	float shaft = ft_line(ax, max(wi, px * 1.6)) * (0.2 + 0.8 * taper);
	float inner = shaft * (0.4 + 1.3 * flow * (0.45 + flow2));
	float wo = 0.16 + 0.17 * taper;
	float q2 = ax / wo;
	float halo = 1.0 / (1.0 + q2 * q2 * 3.0);
	halo *= halo * taper;

	// 丝：从头上贴着芯甩出去，越往后绕得越开；转到背面暗下去，按噪声断成一段一段
	float fil = 0.0;
	if (strands > 0.5) {
		float open = smoothstep(0.0, 0.3, u);
		float wl = max(0.009, px * 0.7);
		vec2 dash = texture(nz_a, vec2(w * 0.05 + seed, 0.37)).rg;
		float rr = 0.05 + 0.2 * open;
		float th = s * 0.62 + 0.8 * sin(s * 0.21 + seed) - t * 4.6 + seed * 6.2832;
		float slope = rr * 0.62 * cos(th);
		float d1 = abs(x - rr * sin(th)) * inversesqrt(1.0 + slope * slope);
		fil = ft_line(d1, wl) * (0.35 + 0.65 * (0.5 + 0.5 * cos(th))) * smoothstep(0.25, 0.5, dash.r);
		if (strands > 1.5) {
			float r2 = 0.09 + 0.32 * open;
			float th2 = s * 0.41 + 1.1 * sin(s * 0.15 - seed) - t * 3.3 + seed * 3.0 + 2.4;
			float slope2 = r2 * 0.41 * cos(th2);
			float d2 = abs(x + r2 * sin(th2)) * inversesqrt(1.0 + slope2 * slope2);
			fil += ft_line(d2, wl) * (0.28 + 0.5 * (0.5 + 0.5 * cos(th2))) * smoothstep(0.3, 0.55, dash.g);
		}
		if (strands > 2.5) {
			float r3 = 0.14 + 0.42 * open;
			float th3 = s * 0.29 - 0.9 * sin(s * 0.11 + seed * 2.0) - t * 2.5 + seed * 5.0 + 4.4;
			float slope3 = r3 * 0.29 * cos(th3);
			float d3 = abs(x - r3 * sin(th3)) * inversesqrt(1.0 + slope3 * slope3);
			fil += ft_line(d3, wl) * (0.22 + 0.4 * (0.5 + 0.5 * cos(th3))) * smoothstep(0.35, 0.6, dash.r * dash.g * 2.0);
		}
		fil *= fine * (0.009 / wl) * (1.0 - u) * smoothstep(0.0, 0.05, u);
	}

	// 尘：留在原地的星点，一明一暗，越往后越稀
	float dust = 0.0;
	if (motes > 0.0) {
		float m1 = texture(nz_b, vec2(x * 0.5 + seed, w * 0.2)).a;
		float m2 = texture(nz_b, vec2(x * 0.35 + 0.47 - seed, w * 0.15 + 0.31)).a;
		float tw = texture(nz_a, vec2(x * 0.6 + t * 0.07, w * 0.1 - t * 0.21 + seed)).r;
		float where = ft_line(ax, 0.1 + 0.2 * smoothstep(0.0, 0.5, u)) * smoothstep(0.02, 0.2, u) * (1.0 - u);
		// 星点只有一两厘米：镜头远了一颗不到一个像素，只剩一片颗粒 —— 那时候不画（远处的闪光交给脚本里的粒子）
		dust = (m1 + m2 * 0.7) * smoothstep(0.3, 0.65, tw) * where * motes * smoothstep(0.024, 0.01, px) * 2.0;
	}

	// 尾巴撕成丝絮
	float fray = clamp((1.0 - u) * 1.9 - u * silk * 1.7, 0.0, 1.0);
	float head = smoothstep(0.0, 0.035, u);      // 头上接在人身后：别露出一截方头
	float edge = smoothstep(0.5, 0.3, abs(UV.y - 0.5));

	vec3 col = c_deep.rgb * halo * 0.22
			+ c_body.rgb * inner * 0.8
			+ c_hot.rgb * (fil * 0.62 + dust + core * 0.35)
			+ c_core.rgb * core * 0.75;
	// 遮挡：芯和内光把背后压暗一些再叠自己的颜色 —— 亮地面上还是段位色，不被冲成一条白线
	float occ = clamp(core * 0.8 + shaft * 0.5 + halo * 0.1, 0.0, 0.85);
	float k = power * fray * head * edge * COLOR.a;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	k *= 1.12;      // 这一档在 sRGB 里叠色：光晕的尾巴偏淡，略提一点
#endif
	ALBEDO = col * k;
	ALPHA = clamp(occ * k, 0.0, 0.9);
}
