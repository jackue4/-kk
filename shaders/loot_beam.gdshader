shader_type spatial;
// 掉落物的品阶光柱（scripts/loot_beam.gd 搭，raid_pickup.gd 用；小样 _tasks/loot_beam/lab.gd）。
// 2026-12-14 负责人：「掉落物的光柱特效不好看，优化一下光效的表现，更细腻」—— 原来是两片交叉的纯色加色面片（一根半透明的色条）。
// 现在是一片绕竖轴转向镜头的面片，里面一层层画出来（照 NovaFx 的原则：形 + 色 + 动 + 碎，不是一个发光的色块）：
//   · 芯：一根针一样的细线，贴地粗一点、越往上越细，颜色只在最芯上一丝近白；
//   · 内光：贴着芯的一层品阶色，被往上流的长条纹调着亮度（看得出光在往上走），里面夹着几缕往上飘的丝絮；
//   · 外晕：很淡、偏深一档的颜色（色相往深处偏），把柱子的体积交代出来；
//   · 丝：绕着芯往上爬的一两股细能量丝（转到背面变暗，断断续续）；
//   · 尘：贴地那一段往上飘的小光点（越高越稀），隔一会儿一节亮斑顺着芯升上去；
//   · 收：顶上不是一刀切 —— 光晕先散成丝絮，芯收成一个针尖；贴地一小团光，接住脚下那圈法阵光。
// 预乘混合：亮的地方略微挡住背后（晴天 / 亮地面上颜色不被冲成白），光晕是加上去的。
// 细线按一个像素的宽度兜底（远处不闪、不断），远处整根放粗一点（远远看得见是这个用处）；镜头钻进柱子里时淡掉。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // R 软云 G 细胞 B 丝絮 A 细颗粒（assets/nova_fx）
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;   // R 长条纹 G 火舌 B 裂纹 A 星点
uniform vec4 c_core : source_color = vec4(1.0, 0.98, 0.9, 1.0);   // 芯上那一丝
uniform vec4 c_hot : source_color = vec4(1.0, 0.9, 0.6, 1.0);     // 丝 / 尘 / 芯的两侧
uniform vec4 c_body : source_color = vec4(1.0, 0.8, 0.3, 1.0);    // 内光（品阶色）
uniform vec4 c_deep : source_color = vec4(0.95, 0.5, 0.12, 1.0);  // 外晕（深一档）
uniform vec2 size = vec2(1.8, 9.0);    // 面片的宽 / 高（米）
uniform float wide = 1.0;              // 整体粗细（箱子的粗一点）
uniform float tall = 1.0;              // 竖向花纹的比例（传送阵那种又粗又高的：和 wide 一起放大，整根等比例变大，不是把细花纹硬拉粗）
uniform vec2 near_fade = vec2(0.7, 2.8);   // 镜头离柱心这么近（水平，米）开始淡 / 淡完
uniform float power = 1.0;
uniform float strands = 1.0;           // 绕芯的能量丝几股（0 / 1 / 2）
uniform float motes = 1.0;             // 上飘的光点多少（0 = 不画）
uniform float pulse = 0.0;             // 顺着芯升上去的亮斑（0 = 不画）
uniform float near_d = 16.0;           // 远处放粗：near_d 米起，到 far_d 米放到 far_k 倍
uniform float far_d = 80.0;
uniform float far_k = 2.6;

varying float v_phase;
varying float v_near;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	vec3 up = MODEL_MATRIX[1].xyz;
	vec3 upn = normalize(up);
	float sx = length(MODEL_MATRIX[0].xyz);
	vec3 to = INV_VIEW_MATRIX[3].xyz - org;
	vec3 flat_to = to - upn * dot(to, upn);
	vec3 side = cross(upn, to);
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
	float k = mix(1.0, far_k, smoothstep(near_d, far_d, length(to)));
	vec3 w = org + side * (VERTEX.x * sx * k) + up * VERTEX.y;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(normalize(cross(side, upn)), 0.0)).xyz;
	v_phase = fract(org.x * 0.173 + org.z * 0.311) * 6.2832;
	v_near = smoothstep(near_fade.x, near_fade.y, length(flat_to));
}

float lb_line(float d, float w) {
	float q = d / w;
	return exp(-q * q);
}

void fragment() {
	float x = (UV.x - 0.5) * size.x / wide;      // 离芯多远（米，箱子按 wide 折回标准粗细）
	float y = (1.0 - UV.y) * size.y / tall;      // 离地多高（米，同样折回标准比例）
	float v = 1.0 - UV.y;
	float t = TIME;
	float px = fwidth(x) + 1e-5;                 // 这一个像素有多宽（米）
	float fine = smoothstep(0.07, 0.022, px);    // 细碎的东西（丝 / 尘）离远了收掉，不留一片闪烁的噪点
	float ax = abs(x);

	// 形：贴地一段鼓一点，往上收成针；顶上 45% 慢慢散掉
	float base = exp(-y * 0.8);
	float tip = smoothstep(1.0, 0.5, v);
	float env = smoothstep(1.0, 0.3, v);
	float foot = smoothstep(0.0, 0.22, y);
	float edge = smoothstep(0.5, 0.3, abs(UV.x - 0.5));

	// 流：两层长条纹往上走（一快一慢），再夹几缕丝絮
	float s1 = texture(nz_b, vec2(y * 0.085 - t * 0.21 + v_phase, x * 0.62 + 0.5)).r;
	float s2 = texture(nz_b, vec2(y * 0.045 - t * 0.37 + v_phase * 1.7, x * 0.31 + 0.23)).r;
	float flow = 0.5 + 1.25 * s1 * (0.45 + s2);
	float silk = texture(nz_a, vec2(x * 0.95 + v_phase, y * 0.13 - t * 0.17)).b;

	// 顶上散成丝絮（不是整根一起变淡）
	float fray = clamp(env * 1.7 - (1.0 - env) * (0.25 + silk * 1.5), 0.0, 1.0);

	// 一节亮斑顺着芯升上去
	float band = 0.0;
	if (pulse > 0.0) {
		float yp = mod(t * 3.4 + v_phase * 2.3, size.y / tall + 7.0) - 1.5;
		float q = (y - yp) / 1.1;
		band = exp(-q * q) * pulse;
	}

	// 芯
	float w0 = (0.011 + 0.03 * base + 0.008 * band) * (0.3 + 0.7 * tip);
	float wc = max(w0, px * 0.75);
	float core = lb_line(ax, wc) * mix(1.0, w0 / wc, 0.55) * (0.82 + 0.18 * s1 + 0.5 * band);
	core *= smoothstep(1.0, 0.72, v);

	// 内光 / 外晕
	float wi = 0.075 + 0.12 * base + 0.02 * band;
	float shaft = lb_line(ax, max(wi, px * 1.6));
	float inner = shaft * flow;
	float wisps = silk * silk * lb_line(ax, 0.17 + 0.2 * base) * 1.5;
	float wo = 0.26 + 0.22 * base;
	float q2 = ax / wo;
	float halo = 1.0 / (1.0 + q2 * q2 * 3.0);
	halo *= halo;

	// 贴地的一团光
	float qy = (y - 0.15) / 1.25;
	float qx = x / 0.34;
	float root = exp(-(qx * qx + qy * qy));

	// 丝：绕着芯往上爬，转到背面暗下去，按噪声断成一段一段
	float fil = 0.0;
	if (strands > 0.5) {
		float rr = (0.042 + 0.11 * base) * (0.25 + 0.75 * tip);
		float wl = max(0.0085, px * 0.7);
		vec2 dash = texture(nz_a, vec2(y * 0.06 - t * 0.09 + v_phase, 0.37)).rg;
		float th = y * 1.5 + 0.9 * sin(y * 0.31 + v_phase) - t * 1.3 + v_phase;      // 螺距有松有紧，不是一条规整的正弦
		float slope = rr * 1.7 * cos(th);
		float d1 = abs(x - rr * sin(th)) * inversesqrt(1.0 + slope * slope);
		fil = lb_line(d1, wl) * (0.4 + 0.6 * (0.5 + 0.5 * cos(th))) * smoothstep(0.3, 0.55, dash.r);
		if (strands > 1.5) {
			float th2 = y * 1.0 + 1.2 * sin(y * 0.23 - v_phase) - t * 0.95 + v_phase + 2.4;
			float r2 = rr * 1.7;
			float slope2 = r2 * 1.2 * cos(th2);
			float d2 = abs(x + r2 * sin(th2)) * inversesqrt(1.0 + slope2 * slope2);
			fil += lb_line(d2, wl) * (0.3 + 0.5 * (0.5 + 0.5 * cos(th2))) * smoothstep(0.25, 0.5, dash.g);
		}
		fil *= fine * tip * foot * (0.0085 / wl);
	}

	// 尘：两层星点一快一慢往上飘，被一层慢慢游走的颗粒噪声遮着，一明一暗；贴地最密，越高越稀
	float dust = 0.0;
	if (motes > 0.0) {
		float m1 = texture(nz_b, vec2(x * 0.55 + v_phase, y * 0.55 - t * 0.33)).a;
		float m2 = texture(nz_b, vec2(x * 0.4 + 0.47 - v_phase, y * 0.4 - t * 0.2 + 0.31)).a;
		float tw = texture(nz_a, vec2(x * 0.8 + t * 0.05, y * 0.35 - t * 0.12 + v_phase)).r;
		float where = lb_line(ax, 0.2 + 0.26 * base) * (0.22 + 0.78 * exp(-y * 0.3));
		dust = (m1 + m2 * 0.7) * smoothstep(0.35, 0.7, tw) * where * motes * fine * foot * 1.8;
	}

	float breathe = 0.9 + 0.1 * sin(t * 1.7 + v_phase);
	vec3 col = c_deep.rgb * halo * 0.2 * fray
			+ c_body.rgb * (inner * 0.8 + wisps * 0.34) * fray
			+ c_body.rgb * root * 0.38
			+ c_hot.rgb * (fil * 0.6 + dust + core * 0.35)
			+ c_core.rgb * core * 0.75;
	// 遮挡：芯和内光把背后压暗一些再叠自己的颜色 —— 晴天 / 亮墙面上还是品阶色，不被冲成一条白线
	float occ = clamp(core * 0.8 + shaft * 0.52 * fray + halo * 0.1 * fray + root * 0.15, 0.0, 0.85);
	float k = power * breathe * foot * edge * v_near;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	k *= 1.12;      // 这一档在 sRGB 里叠色：光晕的尾巴偏淡，略提一点
#endif
	ALBEDO = col * k;
	ALPHA = clamp(occ * k, 0.0, 0.9);
}
