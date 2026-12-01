// 法诀 · 八卦法阵（一张方片上现画）：肩侧的诀盘、天降的天门、落点的预警圈、驻留的阵都用它。
// 由外到里：双圈 + 一圈刻度 → 八个卦象（先天八卦，三爻或断或连）→ 内圈 → 太极（taiji）或一口往里旋的洞（hole）。
// 亮线下面垫一层墨色（白地 / 沙地上也读得出），blend_mix，不做加色叠白。
// open：0 → 1 一笔一笔画出来（刻度先转一圈、卦象逐个亮、太极最后转开）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 col_line : source_color = vec4(1.0, 0.9, 0.62, 1.0);   // 线
uniform vec4 col_glow : source_color = vec4(0.62, 0.4, 1.0, 1.0);   // 法术本色（太极阳面、辉光）
uniform vec4 col_ink : source_color = vec4(0.03, 0.02, 0.08, 1.0);  // 衬底墨色
uniform float alpha = 1.0;
uniform float open = 1.0;
uniform float spin = 0.0;       // 整盘转角（弧度）
uniform float spin_in = 0.0;    // 太极 / 洞自己再转多少
uniform float taiji = 1.0;      // 1 = 中间画太极
uniform float hole = 0.0;       // 1 = 中间是一口洞（天门）
uniform float fill = 0.0;       // 盘面垫多少底色（0 只有线）
uniform float pulse = -1.0;     // ≥ 0：一道圈从外往里收到这个半径（预警）；< 0 不画
uniform float flare = 0.0;      // 出手那一下整盘鼓亮（0 ~ 1）
uniform float lit_n = 8.0;      // 亮着的卦数（诀盘：还剩几发）

int tri_bits(int s) {
	// 先天八卦一圈：乾 巽 坎 艮 坤 震 离 兑
	if (s == 0) { return 7; }
	if (s == 1) { return 3; }
	if (s == 2) { return 2; }
	if (s == 3) { return 1; }
	if (s == 4) { return 0; }
	if (s == 5) { return 4; }
	if (s == 6) { return 5; }
	return 6;
}

float ring(float r, float at, float w, float aa) {
	return 1.0 - smoothstep(w, w + aa, abs(r - at));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r) * 1.4, 0.004);
	float a = atan(p.y, p.x) + spin;
	float af = fract(a / TAU);                  // 0 ~ 1 一圈

	float o1 = clamp(open * 3.0, 0.0, 1.0);          // 外圈
	float o2 = clamp(open * 3.0 - 0.8, 0.0, 1.0);    // 卦象
	float o3 = clamp(open * 3.0 - 1.8, 0.0, 1.0);    // 中心

	// ---- 外圈 + 刻度（按角度扫出来）
	float sweep = step(af, o1 + 0.001);
	float line = (ring(r, 0.955, 0.012, aa) + ring(r, 0.875, 0.006, aa)) * sweep;
	float tk = abs(fract(af * 72.0) - 0.5);
	float taa = max(fwidth(af * 72.0) * 1.2, 0.02);
	float tick = (1.0 - smoothstep(0.1, 0.1 + taa, tk)) * step(0.885, r) * step(r, 0.945) * sweep;
	float big = abs(fract(af * 8.0 + 0.5) - 0.5);
	float baa = max(fwidth(af * 8.0) * 1.2, 0.004);
	tick = max(tick * 0.55, (1.0 - smoothstep(0.012, 0.012 + baa, big)) * step(0.80, r) * step(r, 0.955) * sweep);

	// ---- 卦象：八格，每格三爻
	float sf = af * 8.0;
	int s = int(floor(sf));
	float f = fract(sf);
	int bits = tri_bits(s);
	float gua = 0.0;
	float faa = max(fwidth(sf) * 1.3, 0.01);
	for (int k = 0; k < 3; k++) {
		float at = 0.565 + float(k) * 0.092;
		float band = ring(r, at, 0.026, aa);
		float span = smoothstep(0.17, 0.17 + faa, f) * (1.0 - smoothstep(0.83 - faa, 0.83, f));
		bool solid = ((bits >> (2 - k)) & 1) == 1;
		if (!solid) {
			span *= 1.0 - (smoothstep(0.43 - faa, 0.43, f) * (1.0 - smoothstep(0.57, 0.57 + faa, f)));
		}
		gua = max(gua, band * span);
	}
	float seg_on = step(float(s) + 0.5, o2 * 8.0);
	float seg_lit = step(float(s) + 0.5, lit_n);
	gua *= seg_on;

	// ---- 内圈
	float inner = ring(r, 0.455, 0.008, aa) * o2;

	// ---- 中心：太极 / 洞
	float R = 0.385;
	float ca = cos(spin_in - spin);
	float sa = sin(spin_in - spin);
	vec2 q = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca) / R;
	float qr = length(q);
	float in_c = (1.0 - smoothstep(1.0 - aa / R, 1.0, qr)) * o3;
	float yang = step(0.0, q.x);
	float up = length(q - vec2(0.0, 0.5));
	float dn = length(q + vec2(0.0, 0.5));
	yang = mix(yang, 1.0, 1.0 - smoothstep(0.5 - aa / R, 0.5, up));
	yang = mix(yang, 0.0, 1.0 - smoothstep(0.5 - aa / R, 0.5, dn));
	yang = mix(yang, 0.0, 1.0 - smoothstep(0.15 - aa / R, 0.15, up));
	yang = mix(yang, 1.0, 1.0 - smoothstep(0.15 - aa / R, 0.15, dn));
	float c_rim = ring(qr, 1.0, 0.03, aa / R) * o3;

	// 洞：往里旋的几道臂
	float ha = atan(q.y, q.x);
	float swirl = 0.5 + 0.5 * sin(ha * 3.0 + qr * 7.0 - TIME * 5.0);
	swirl = swirl * swirl * (1.0 - qr * 0.6);

	// ---- 预警圈
	float pl = 0.0;
	if (pulse >= 0.0) {
		pl = ring(r, pulse, 0.02, aa * 2.0) * step(r, 0.95);
	}

	// ---- 合成
	float lines = clamp(line + tick + inner + c_rim * max(taiji, hole) + pl, 0.0, 1.0);
	float gl = gua;
	float disc = (1.0 - smoothstep(0.955, 0.955 + aa, r)) * o1;

	vec3 col = col_ink.rgb;
	float al = disc * fill * 0.62;
	// 线的墨色衬底（比线宽一圈）
	float under = clamp((line + tick + inner + gua) * 2.2, 0.0, 1.0);
	al = max(al, under * 0.55);

	// 中心
	if (taiji > 0.5) {
		vec3 ty = mix(col_ink.rgb * 1.6 + col_glow.rgb * 0.08, mix(col_glow.rgb, col_line.rgb, 0.25 + 0.5 * flare), yang);
		col = mix(col, ty, in_c);
		al = max(al, in_c * 0.92);
	} else if (hole > 0.5) {
		vec3 hc = mix(col_ink.rgb, col_glow.rgb * 0.9, swirl * 0.7 + pow(qr, 3.0) * 0.5);
		col = mix(col, hc, in_c);
		al = max(al, in_c * 0.95);
	}

	// 卦象：亮着的 = 线色，用掉的 = 暗
	vec3 gcol = mix(col_glow.rgb * 0.35 + col_ink.rgb, mix(col_line.rgb, col_glow.rgb, 0.18), seg_lit);
	col = mix(col, gcol, gl);
	al = max(al, gl * mix(0.55, 1.0, seg_lit));

	vec3 lcol = mix(col_line.rgb, vec3(1.0), 0.25 + 0.6 * flare);
	col = mix(col, lcol, lines);
	al = max(al, lines);

	// 鼓亮：整盘往法术本色上提
	col += col_glow.rgb * flare * 0.45 * (lines + gl * seg_lit + in_c * 0.4);
	// 盘外一圈薄薄的辉光
	float halo = (1.0 - smoothstep(0.955, 1.0, r)) * smoothstep(0.9, 0.955, r) * o1;
	col = mix(col, col_glow.rgb, halo * 0.5 * (1.0 - lines));
	al = max(al, halo * (0.25 + 0.5 * flare));

	ALBEDO = col;
	ALPHA = clamp(al * alpha, 0.0, 1.0);
}
