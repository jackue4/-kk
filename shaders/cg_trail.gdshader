// 苍鸿 M1 的分层刀光拖尾（2026-12-14，_tasks/sword_m1/DESIGN.md）。
// 负责人看了第一版：「刀光的拖尾还是不够细腻，没有层次感」，给的参考是一圈赤红的回旋斩 —— 白热的刃线、饱和的色带、往里撕成流丝的暗红拖尾、几道细的副弧、碎屑。
// 贴在 scripts/heroes/cg_m1_fx.gd 的 arc_mesh 上：UV.x 沿弧 0 → 1（1 = 刀头去的那一头）；UV.y = EDGE 是刃口，往 0 是刀身（朝圆心），往 1 是刃外的柔光。
// 不是「一整片新月慢慢淡掉」（老的 blade_wave），是刀头沿着弧扫过去、身后留下一条越来越细的尾巴，尾巴再从后往前散：
//   age 0 → sweep：刀头从弧的一头扫到另一头（先快后慢）；尾巴尖随后追上来。sym = 1 时没有头尾（飞出去的一弯剑气）。
// 从刃口往里：白热的亮芯 → 贴着亮芯的一道刀色细缝 → 浅色 → 刀色 → 深色的半透明拖尾；拖尾被顺着弧的流丝撕成一缕缕（越靠里、越靠尾越稀）；
// 刀身里再压两根亮的细丝线；刃外是一圈刀色的柔光（白地 / 亮天上亮芯靠它衬出来）和一道很细的深色勾线。越往尾越冷（白热 → 浅 → 深）。
// blend_mix，不叠白：是「刀光」不是光团。噪声用整数哈希（两档渲染器 / 手机上结果一致）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

const float EDGE = 0.86;        // 和 cg_m1_fx.gd 的 ARC_EDGE 一致

uniform vec4 col_hot : source_color = vec4(1.0, 0.97, 0.92, 1.0);    // 亮芯
uniform vec4 col_light : source_color = vec4(1.0, 0.7, 0.72, 1.0);   // 浅色
uniform vec4 col_body : source_color = vec4(1.0, 0.25, 0.36, 1.0);   // 刀色
uniform vec4 col_deep : source_color = vec4(0.42, 0.03, 0.12, 1.0);  // 深色（拖尾 / 勾线）
uniform float alpha = 1.0;
uniform float age = 0.0;        // 0 → 1：从出刀到散尽
uniform float sweep = 0.3;      // 刀头用生命的前多少扫完整条弧
uniform float thick = 0.85;     // 刀身多厚（1 = 网格的整个宽度）；副弧给 0.2 上下 = 一根细线
uniform float arc_len = 3.0;    // 这条弧张开多少弧度：流丝的疏密、刀头的尖按它算，不同张角的弧看起来一样
uniform float seed = 0.0;
uniform float halo = 0.55;      // 刃外那圈柔光多重
uniform float threads = 1.0;    // 刀身里的细丝线（0 = 不画）
uniform float linger = 1.0;     // 尾巴留多久（越大散得越晚）
uniform float sym = 0.0;        // 1 = 两头对称的一弯、没有头尾
uniform float mirror = 0.0;     // 1 = 直的光带（飞剑射过去留在路上的那一道）：中线是亮芯，两边对称地往外是色带 / 流丝，没有刃外柔光

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash2(ivec2 p) {
	return float(hash_u(uint(p.x) * 1973u + uint(p.y) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

float vnoise(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + ivec2(1, 0));
	float c = hash2(i + ivec2(0, 1));
	float d = hash2(i + ivec2(1, 1));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	if (mirror > 0.5) {
		v = EDGE * (1.0 - abs(UV.y - 0.5) * 2.0);
	}
	// ---- 时间轴：刀头在哪、尾巴尖在哪 ----
	float x = clamp(age / max(sweep, 0.001), 0.0, 1.0);
	float hu = 1.0 - (1.0 - x) * (1.0 - x);
	float te = clamp((age - sweep * 0.5) / max(1.0 - sweep * 0.5, 0.001), 0.0, 1.0);
	float tu = min(pow(te, 1.6 * linger) * 1.03 - 0.03, hu - 0.002);
	float du = hu - u;                                   // 在刀头后面多远（按 u）
	float d = du / max(hu - tu, 0.002);                  // 0 = 刀头 … 1 = 尾巴尖
	float s = du * arc_len;                              // 在刀头后面多远（按弧度）
	float vis = step(0.0, du) * step(d, 1.0);
	// 沿弧的粗细：刀头一截收成尖（约 0.4 弧度长的笔锋），往尾越来越细；弧的两头本来就薄一点
	float w = pow(clamp(1.0 - d, 0.0, 1.0), 0.6) * pow(clamp(s / 0.4, 0.0, 1.0), 0.8) * mix(0.5 + 0.5 * sin(3.14159 * clamp(u, 0.0, 1.0)), 1.0, mirror);
	float heat = (1.0 - smoothstep(0.0, 0.55, s)) * (1.0 - smoothstep(sweep, sweep + 0.3, age));
	if (sym > 0.5) {
		// 对称的一弯：整条一起在，从两头和内侧往中间散
		d = clamp(age * 0.6 + abs(u - 0.5) * 0.9, 0.0, 1.0);      // 越靠两头越碎
		vis = 1.0;
		w = pow(max(sin(3.14159 * clamp(u, 0.0, 1.0)), 0.0), 0.75) * (1.0 - 0.35 * smoothstep(0.4, 1.0, age));
		heat = 1.0 - smoothstep(0.0, 0.35, age);
	}
	float bw = EDGE * thick * w;                         // 刀身在 v 里占多宽
	vec3 col;
	float a;
	if (v <= EDGE) {
		float q = (EDGE - v) / max(bw, 1e-4);            // 0 = 刃口 … 1 = 刀身的内缘
		float sx = u * arc_len;
		float n = vnoise(vec2(sx * 1.6 + seed * 17.0 + 40.0, q * 7.0 + seed * 5.0 + 20.0)) * 0.62
				+ vnoise(vec2(sx * 4.3 - age * 1.2 + seed * 3.0 + 90.0, q * 17.0 + 13.0)) * 0.38;
		// 亮芯占刀身多宽：刀头粗、越往尾越细；细线（副弧）里它占大半
		float cw = clamp(mix(0.13, 0.06, d) / max(thick, 0.15), 0.0, 0.62);
		float core = 1.0 - smoothstep(cw * 0.75, cw, q);
		col = mix(col_light.rgb, col_body.rgb, smoothstep(cw, cw + 0.3, q));
		col = mix(col, col_deep.rgb, smoothstep(0.4, 0.85, q));
		float gap = smoothstep(cw, cw + 0.015, q) * (1.0 - smoothstep(cw + 0.03, cw + 0.09, q));
		col = mix(col, col_body.rgb, gap * 0.8);
		col = mix(col, col_deep.rgb, smoothstep(0.5, 1.0, d) * 0.55);
		// 流丝：越靠里、越靠尾、越老，留下来的丝越少
		float keep = n * 1.6 + (1.0 - q) * 1.5 - 0.75 - d * 0.75 - smoothstep(0.45, 1.0, age) * 0.55;
		float body = smoothstep(0.2, 0.3, keep) * (1.0 - smoothstep(0.93, 1.0, q));
		a = body * mix(0.96, 0.42, smoothstep(0.3, 1.0, q));
		// 两根细丝线：比周围亮一档，刀身撕碎之后它们还在
		float t1 = (1.0 - smoothstep(0.012, 0.03, abs(q - (0.38 + 0.05 * sin(sx * 2.3 + seed * 9.0)))))
				* smoothstep(0.03, 0.12, d) * (1.0 - smoothstep(0.55, 0.85, d));
		float t2 = (1.0 - smoothstep(0.01, 0.025, abs(q - (0.68 + 0.06 * sin(sx * 1.7 + seed * 4.0 + 2.0)))))
				* smoothstep(0.1, 0.2, d) * (1.0 - smoothstep(0.4, 0.7, d));
		float th = max(t1, t2 * 0.8) * threads;
		col = mix(col, mix(col_light.rgb, col_hot.rgb, 0.4), th);
		a = max(a, th * 0.9);
		// 亮芯：刀头白热，往尾退成浅色
		col = mix(col, mix(col_hot.rgb, col_light.rgb, smoothstep(0.35, 0.95, d)), core);
		a = max(a, core * (1.0 - smoothstep(0.9, 1.0, d)));
		col = mix(col, col_hot.rgb, heat * (1.0 - 0.55 * clamp(q, 0.0, 1.0)));
		a *= step(q, 1.0);
	} else {
		float g = (v - EDGE) / ((1.0 - EDGE) * max(w, 0.05));
		float glow = clamp(1.0 - g, 0.0, 1.0);
		glow *= glow;
		col = mix(col_body.rgb, col_light.rgb, clamp(glow * 0.5 + heat * 0.5, 0.0, 1.0));
		a = glow * halo * (1.0 - smoothstep(0.45, 1.0, d));
		// 贴着刃口的一道深色细勾线
		float ink = (1.0 - smoothstep(0.05, 0.16, g)) * (1.0 - heat);
		col = mix(col, col_deep.rgb, ink * 0.7);
		a = max(a, ink * 0.75 * step(0.02, w) * (1.0 - smoothstep(0.7, 1.0, d)));
	}
	a *= vis * (1.0 - smoothstep(0.8, 1.0, age));
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
