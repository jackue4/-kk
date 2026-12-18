shader_type spatial;
// 掉落物脚下的法阵圈 / 撤离传送阵的阵面（scripts/loot_beam.gd 的 ring() / disc() 搭；小样 _tasks/loot_beam/lab.tscn）。
// 2026-12-14 负责人：「脚下的法阵圈也一起优化一下」「传送阵的光效也同步优化」—— 原来是 mob_ring 那种一道粗圈 + 一片均匀的底光
// （怪脚下的圈还用 mob_ring，没动）。现在一张贴地面片里一层层画，和光柱（loot_beam.gdshader）一套颜色：
//   · 外圈：一道细亮线 + 贴着它的一圈柔光，里面再套一道发丝线；两道线之间一圈慢慢转的刻度（每四格一道长的）；
//   · 内圈（spokes > 0）：断成几段、反着转，断口上各一颗小点（箱子 6 段、传承碎片 8 段；单件 / 传承材料不画 —— 远看靠圈的形状分种类）；
//   · 阵纹（glyph）：内接的三角 / 六芒，发丝细，慢慢转（品阶高的才有）；
//   · 光池：中间一摊被两层反着转的丝絮噪声搅着的光（不是一片均匀的底色），外圈内侧一道很淡的光带；
//   · 涟漪：一道细环从中心慢慢推到外圈、淡掉；圈上零星几颗一明一暗的星点。
// 预乘混合：线和光池略微压住地面再叠自己的颜色（亮地砖上还是品阶色，不冲成白圈）。细线按一个像素兜底，细碎的东西离远了收掉。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // R 软云 G 细胞 B 丝絮 A 细颗粒（assets/nova_fx）
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;   // R 长条纹 G 火舌 B 裂纹 A 星点
uniform vec4 c_core : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform vec4 c_deep : source_color = vec4(0.95, 0.5, 0.12, 1.0);
uniform float power = 1.0;
uniform float spokes = 0.0;        // 内圈断成几段（0 = 不画内圈）
uniform float ticks = 36.0;        // 刻度几格（4 的倍数）
uniform float glyph = 0.0;         // 阵纹：0 没有 / 1 三角 / 2 六芒
uniform float motes = 1.0;         // 星点多少
uniform float thin = 1.0;          // 线的粗细（大阵面的线按比例收细）
uniform float grain = 1.0;         // 噪声 / 星点的密度（= 圈的半径 ÷ 0.9 米：大圈上的星点还是那么小）
uniform float spin = 1.0;          // 转速（大阵转得慢）
uniform float plate = 0.0;         // 阵面底板：把圈里的地面压暗一层、染一点深色（传送阵的浅色石台上线才看得清；掉落物的圈不用）

varying float v_phase;

void vertex() {
	v_phase = fract(MODEL_MATRIX[3].x * 0.173 + MODEL_MATRIX[3].z * 0.311) * 6.2832;
}

float lr_line(float d, float w) {
	float q = d / w;
	return exp(-q * q);
}

vec2 lr_rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// 到内接正 n 边形（外接圆半径 rad）的边有多远
float lr_poly(vec2 q, float n, float rad) {
	float an = TAU / n;
	float k = mod(atan(q.y, q.x), an) - an * 0.5;
	return abs(length(q) * cos(k) - rad * cos(an * 0.5));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME * spin;
	float px = fwidth(r) + 1e-5;
	float fine = smoothstep(0.07, 0.022, px);      // 细碎的东西离远了收掉
	float rs = max(r, 0.08);

	// 外圈：细线 + 柔光 + 里面一道发丝线
	float d0 = abs(r - 0.86);
	float w0 = 0.0105 * thin;
	float wl = max(w0, px * 0.75);
	float ring = lr_line(d0, wl) * mix(1.0, w0 / wl, 0.5);
	float q0 = d0 / 0.05;
	float glow = 1.0 / (1.0 + q0 * q0);
	glow *= glow;
	float wh = 0.005 * thin;
	float whl = max(wh, px * 0.7);
	float hair = lr_line(abs(r - 0.775), whl) * mix(1.0, wh / whl, 0.6) * 0.6;

	// 刻度：两道线之间，慢慢转；每四格一道长的
	float ta = (a + t * 0.22 + v_phase) * ticks / TAU;
	float cell = floor(ta);
	float tf = abs(fract(ta) - 0.5);
	float major = 1.0 - step(0.5, mod(cell, 4.0));
	float taw = px * ticks / (TAU * rs);
	float tw = 0.07 * thin + 0.03;
	float r_in = mix(0.818, 0.792, major);
	float tick = smoothstep(tw + taw, tw - taw * 0.5, tf)
			* smoothstep(r_in - px, r_in + px, r) * smoothstep(0.848 + px, 0.848 - px, r)
			* mix(0.5, 1.0, major) * fine;

	// 内圈：断成几段、反着转，断口上一颗小点
	float dash = 0.0;
	if (spokes > 0.5) {
		float sa = (a - t * 0.33 + v_phase) * spokes / TAU;
		float sf = abs(fract(sa) - 0.5);
		float saw = px * spokes / (TAU * rs);
		float wd = max(0.008 * thin, px * 0.75);
		dash = lr_line(abs(r - 0.6), wd) * smoothstep(0.37 + saw, 0.35 - saw, sf);
		vec2 dd = vec2((0.5 - sf) * TAU * r / spokes, r - 0.6);
		dash += lr_line(length(dd), max(0.013 * thin, px)) * 0.9 * fine;
	}

	// 阵纹：内接三角 / 六芒
	float gl = 0.0;
	if (glyph > 0.5) {
		vec2 q = lr_rot(p, t * 0.11 + v_phase);
		float wg = max(0.0045 * thin, px * 0.7);
		gl = lr_line(lr_poly(q, 3.0, 0.775), wg);
		if (glyph > 1.5) {
			gl += lr_line(lr_poly(-q, 3.0, 0.775), wg);
		}
		gl *= step(r, 0.775) * 0.5 * fine * mix(1.0, 0.0045 * thin / wg, 0.5);
	}

	// 光池：两层反着转的噪声搅着；外圈内侧一道淡光带
	float n1 = texture(nz_a, lr_rot(p, t * 0.07 + v_phase) * 0.55 * grain + 0.5).b;
	float n2 = texture(nz_a, lr_rot(p, -t * 0.05) * 0.8 * grain + 0.37).r;
	float pool = exp(-r * r * 3.4) * (0.3 + 1.0 * n1 * (0.4 + n2));
	float qb = (r - 0.81) / 0.13;
	float belt = exp(-qb * qb) * (0.35 + 0.65 * n2) * step(r, 0.86);

	// 涟漪：从中心推到外圈
	float rp = fract(t * 0.3 + v_phase * 0.159);
	float rip = lr_line(r - rp * 0.84, max(0.016 * thin, px)) * (1.0 - rp) * smoothstep(0.0, 0.18, rp);

	// 星点
	float dust = 0.0;
	if (motes > 0.0) {
		float st = texture(nz_b, p * 0.9 * grain + vec2(t * 0.013, -t * 0.021) + v_phase).a;
		float tw2 = texture(nz_a, p * 0.7 * grain - vec2(t * 0.04, t * 0.027)).r;
		float qd = (r - 0.8) / 0.15;
		dust = st * smoothstep(0.38, 0.7, tw2) * (exp(-qd * qd) + 0.45 * exp(-r * r * 5.0)) * motes * fine * 1.6;
	}

	float breathe = 0.9 + 0.1 * sin(TIME * 1.7 + v_phase);
	vec3 col = c_deep.rgb * (glow * 0.26 + belt * 0.16)
			+ c_body.rgb * (pool * 0.5 + rip * 0.42 + glow * 0.24)
			+ c_hot.rgb * (ring * 0.7 + hair + tick * 0.7 + dash * 0.8 + gl + dust)
			+ c_core.rgb * ring * 0.4;
	float pm = plate * smoothstep(0.875, 0.85, r);
	col += c_deep.rgb * pm * (0.12 + 0.1 * n2);
	float occ = clamp(ring * 0.65 + (hair + tick + dash + gl) * 0.4 + pool * 0.2 + glow * 0.14 + rip * 0.15 + pm * 0.55, 0.0, 0.82);
	float k = power * breathe * smoothstep(1.0, 0.95, r);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	k *= 1.12;
#endif
	ALBEDO = col * k;
	ALPHA = clamp(occ * k, 0.0, 0.9);
}
