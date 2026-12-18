shader_type spatial;
// 超能飞行 · 身前冲破大气的光幕（2026-12-15 FL-04，scripts/flight/fl_fx.gd）。
// 负责人：「前面的大气冲破的特效太浓了……不要这么厚重的漫画风，要更加细腻的光线」。
// 原来用 fl_sheath.gdshader：四段硬色阶 + 墨边的实心火（一口烧红的激波碗 + 一条条火舌），把人裹成一团。
// 现在同一个抛物面壳（鼻尖在前、口朝后，UV.y = 0 鼻尖 → 1 尾口，UV.x 绕一圈）上只画光，照掉落物光柱的原则（形 + 色 + 动 + 碎）：
//   · 弧：壳的轮廓上一道细亮边（按视线和壳面的夹角算）—— 侧面看是拳头前一道弓形激波线，背后看是围着人的一圈细光环，越往后越淡；
//   · 丝：一根根发丝细的光线贴着壳往后流，各走各的速度、长短不一（rays 根，越热越多）；
//   · 幕：很薄的一层段位色，被往后流的长条纹调着亮度，只在掠射角上看得见，交代体积；
//   · 尖：鼻尖上一小团压缩出来的亮光（heat 高了才有）；
//   · 鞘：贴着壳往后流的丝状纹（一缕一缕极细的亮丝，尾上被撕开）—— 再入大气时裹在身上的那层等离子；
//   · 环：一圈圈激波细环从鼻尖往后掠，有亮有暗有缺 —— 冲破一层层空气；
//   · 色：鼻尖白热 → 往后段位色 → 尾上深一档；
//   · 尘：顺着壳往后飘的星点。
// 人不会被糊住：落在「镜头和人之间」的那部分按 body_pos / body_r 打 near_k 折；贴近镜头的收掉。
// 预乘混合，不读屏幕、不现算噪声。同一个着色器画两层：前面一口短的（弧 + 尖为主）、后面一口长的（丝 + 尘为主）。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // R 软云 G 细胞 B 丝絮 A 细颗粒（assets/nova_fx）
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;   // R 长条纹 G 火舌 B 裂纹 A 星点
uniform vec4 c_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_hot : source_color = vec4(0.86, 0.93, 1.0, 1.0);
uniform vec4 c_body : source_color = vec4(0.62, 0.76, 0.95, 1.0);
uniform vec4 c_deep : source_color = vec4(0.4, 0.55, 0.85, 1.0);
uniform float arc = 1.0;         // 轮廓上那道细亮边（弓形激波）
uniform float veil = 1.0;        // 薄薄的一层幕
uniform float tip = 0.0;         // 鼻尖的亮光（驻点：压得最狠、最白热的那一点）
uniform float silk = 0.0;        // 贴着壳往后流的丝状纹（等离子鞘：一缕一缕极细的亮纹）
uniform float rings = 0.0;       // 一圈圈往后掠的激波细环（0 = 不画；数 = 壳上同时大约几圈）
uniform float rays = 12.0;       // 往后流的光线几根（0 = 不画）
uniform float ray_k = 1.0;       // 光线多亮
uniform float motes = 0.0;       // 星点多少
uniform float reach = 0.7;       // 光往后裹到壳的几成
uniform float flow = 3.0;        // 往后流多快
uniform vec2 dims = vec2(1.2, 4.0);   // 壳的最大半径 / 长（米）：把花纹折成米
uniform float shape = 0.0;       // 壳的形状：0 = 抛物面（越往后越张开），1 = 彗星形（先鼓出去再收成一根尾巴；fl_fx.gd 的 comet_r）
uniform float seed = 0.0;
uniform float alpha = 1.0;
uniform vec3 body_pos = vec3(0.0);   // 人的身体中心（世界坐标）
uniform float body_r = 0.9;          // 身体大概多大一团
uniform float near_k = 0.3;          // 挡在镜头和人之间的那部分打几折
uniform float near_a = 4.0;          // 离镜头这么近（米）以内不画
uniform float near_b = 12.0;         // 到这么远才画满

float fv_hash(float n) {
	uint x = uint(int(floor(n))) * 747796405u + 2891336453u;      // 先转有符号：负数直接转无符号在有的显卡上没定义
	x = ((x >> ((x >> 28u) + 4u)) ^ x) * 277803737u;
	x ^= x >> 22u;
	return float(x & 0xFFFFu) / 65535.0;
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = TIME * flow;
	float ym = v * dims.y;                       // 离鼻尖多远（米）
	float fres = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float along = 1.0 - smoothstep(0.0, reach, v);
	float tail = 1.0 - smoothstep(0.82, 1.0, v);      // 壳的尾口前收干净

	// 流：两层长条纹往后走（绕一圈的方向用整数倍频：接缝处连续）
	float s1 = texture(nz_b, vec2(ym * 0.09 - t * 0.21 + seed, u * 3.0)).r;
	float s2 = texture(nz_b, vec2(ym * 0.05 - t * 0.37 + seed * 1.7, u * 2.0 + 0.23)).r;
	float stripe = 0.4 + 1.3 * s1 * (0.45 + s2);

	// 弧：轮廓上一道细线 + 贴着它的一圈柔光
	float f2 = fres * fres;
	float rim_line = f2 * f2 * f2 * f2;
	float rim_glow = f2 * fres;
	float a_line = rim_line * along * (0.7 + 0.3 * s1);
	float a_glow = rim_glow * along * along;

	// 幕：只在掠射角上看得见
	float film = f2 * along * stripe * 0.5;

	// 尖：鼻尖一小团光（驻点），外面再套一圈淡的
	float qn = v / 0.06;
	float nose = exp(-qn * qn) + 0.35 * exp(-v / 0.16);

	// 丝：贴着壳往后流的等离子纹 —— 两层长条纹绕一圈铺得很密、三次方收细，只剩一缕一缕的亮丝；从鼻尖起，越往后越稀
	float plasma = 0.0;
	if (silk > 0.0) {
		float k1 = texture(nz_b, vec2(ym * 0.055 - t * 0.26 + seed * 3.1, u * 8.0)).r;
		float k2 = texture(nz_b, vec2(ym * 0.03 - t * 0.41 + seed * 5.3, u * 5.0 + 0.4)).r;
		float tear = texture(nz_a, vec2(u * 3.0 + seed, ym * 0.08 - t * 0.12)).b;      // 尾上撕开
		float back = 1.0 - smoothstep(reach * 0.25, reach * 1.15, v);
		plasma = (k1 * k1 * k1 * 1.9 + k2 * k2 * k2 * 1.2) * back * smoothstep(0.0, 0.06, v);
		plasma *= clamp(back * 1.8 - (1.0 - back) * tear * 1.6, 0.0, 1.0) * (0.3 + 0.7 * fres) * tail;
	}

	// 环：一圈圈激波细环从鼻尖往后掠（冲破一层层空气）。每圈亮度不一样、有的缺，间隔不死板
	float hoop = 0.0;
	if (rings > 0.0) {
		float rp = v * rings - t * 0.34 + (texture(nz_a, vec2(u + seed, t * 0.03)).r - 0.5) * 0.1 + seed;      // 圈身只微微起伏（用软云：条纹噪声会把圈抖成锯齿）
		float rid = floor(rp);
		float rf = fract(rp) - 0.5;
		float rw = max(0.028 * rings / max(dims.y, 0.5), (fwidth(v * rings) + 1e-5) * 0.8);
		float rq = rf / rw;
		float pick = fv_hash(rid * 5.0 + 11.0 + floor(seed * 91.0));
		hoop = exp(-rq * rq) * smoothstep(0.25, 0.6, pick) * (0.5 + 0.5 * pick);
		hoop *= smoothstep(0.04, 0.2, v) * (1.0 - smoothstep(reach * 0.45, reach * 1.1, v)) * tail * (0.35 + 0.65 * fres);
	}

	// 丝：一根根光线贴着壳往后流。每一格一根，位置 / 快慢 / 长短各不一样
	float ray = 0.0;
	if (rays > 0.5) {
		float cell = u * rays;
		float id = floor(cell);
		float r1 = fv_hash(id + seed * 97.0);
		float r2 = fv_hash(id * 3.0 + 17.0 + seed * 131.0);
		float r3 = fv_hash(id * 7.0 + 5.0 + seed * 53.0);
		float off = (r1 - 0.5) * 0.6;
		float dx = fract(cell) - 0.5 - off;
		// 这一格在壳上有多宽（米）：把线宽折成「格」
		float rv = shape > 0.5 ? pow(max(sin(3.14159 * pow(max(v, 0.002), 0.62)), 0.0), 0.8) : pow(max(v, 0.002), 0.55);
		float circ = 6.2832 * max(rv * dims.x, 0.05);
		float cw = circ / rays;
		float pxc = fwidth(cell) + 1e-5;
		float w0 = 0.012 / cw;
		float wl = max(w0, pxc * 0.7);
		float q = dx / wl;
		float hair = exp(-q * q) * min(w0 / wl * 1.6, 1.0);
		// 一截一截往后跑：头亮、身后拖一小段
		float ph = fract(ym * (0.1 + 0.08 * r2) - t * (0.22 + 0.3 * r3) + r1 * 7.0);
		float seg = smoothstep(0.0, 0.5, ph) * smoothstep(1.0, 0.86, ph);
		ray = hair * seg * seg * (0.45 + 0.55 * r2) * smoothstep(0.03, 0.16, v) * tail * (1.0 - smoothstep(reach * 0.6, reach * 1.25, v));
		ray *= 0.35 + 0.65 * fres;
	}

	// 尘
	float dust = 0.0;
	if (motes > 0.0) {
		float m1 = texture(nz_b, vec2(u * 4.0 + seed, ym * 0.22 - t * 0.16)).a;
		float m2 = texture(nz_b, vec2(u * 3.0 - seed, ym * 0.15 - t * 0.1 + 0.31)).a;
		dust = (m1 + m2 * 0.7) * motes * smoothstep(0.05, 0.25, v) * tail * (1.0 - smoothstep(reach * 0.7, reach * 1.3, v)) * 1.6;
	}

	// 挡在镜头和人之间的：打折，人始终看得见
	vec3 bv = (VIEW_MATRIX * vec4(body_pos, 1.0)).xyz;
	vec3 rd = normalize(VERTEX);
	float bz = dot(bv, rd);
	float perp = length(bv - rd * bz);
	float hide = (1.0 - smoothstep(body_r * 0.75, body_r * 1.35, perp)) * step(length(VERTEX), bz - body_r * 0.2);
	float k = alpha * mix(1.0, near_k, hide) * smoothstep(near_a, near_b, length(VERTEX)) * tail;

	// 色：鼻尖白热 → 往后段位色 → 尾上深一档（再入大气的那种温度渐变）
	float warm = smoothstep(0.0, reach * 0.5, v);
	float cool = smoothstep(reach * 0.35, reach, v);
	vec3 c_flow = mix(mix(c_hot.rgb, c_body.rgb, warm), c_deep.rgb, cool * 0.7);
	vec3 col = c_deep.rgb * a_glow * 0.22 * arc
			+ c_body.rgb * (film * veil + a_glow * 0.35 * arc + nose * tip * 0.5)
			+ c_flow * (plasma * silk * 0.75 + hoop * 0.6)
			+ c_hot.rgb * (a_line * 0.55 * arc + ray * ray_k * 0.8 + dust + nose * tip * 0.35)
			+ c_core.rgb * (a_line * 0.5 * arc + ray * ray_k * 0.35 + nose * nose * tip * 0.5 + plasma * silk * (1.0 - warm) * 0.4 + hoop * (1.0 - warm) * 0.3);
	float occ = clamp(a_line * 0.5 * arc + film * veil * 0.45 + a_glow * 0.18 * arc + ray * ray_k * 0.4 + nose * tip * 0.35
			+ plasma * silk * 0.4 + hoop * 0.35, 0.0, 0.8);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	k *= 1.12;
#endif
	ALBEDO = col * k;
	ALPHA = clamp(occ * k, 0.0, 0.85);
}
