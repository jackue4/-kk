// NY-01 曼哈顿的楼：按「面的种类 + 样式」画固有色（完整楼网格 ny_bldg 和 DK 体素四边形 ny_dk 共用，接缝处窗格对得上）。
// 种类：0 开窗的墙、1 屋顶、2 素面（檐口 / 设备间 / 水塔架）、4 时代广场的广告屏（自发光）、5 水塔桶（木条 + 铁箍）、6 金属（尖顶、克莱斯勒冠顶）
// 样式（PAL 下标）：0 米黄石 1 砂岩 2 红砖 3 褐石 4 灰石 5 白 6 蓝玻璃 7 浅天蓝玻璃 8 灰蓝玻璃 9 赤陶 10 帝国大厦石灰岩 11 不锈钢 12 薄荷 13 蜜桃
// m = 墙：沿墙的世界米数, 离楼脚高度 / 顶：世界 x, z；hh = 楼高米。只能在 fragment() 里调（用了 fwidth）
// SCN-12：太阳底下不过曝（最亮 0.89），玻璃三档都往天蓝靠、不发绿。ny_level.gd 的 _PAL（碎块颜色）是同一份，要一起改
const vec3 PAL[14] = {
	vec3(0.89, 0.84, 0.72), vec3(0.89, 0.77, 0.58), vec3(0.82, 0.45, 0.36), vec3(0.66, 0.45, 0.38),
	vec3(0.83, 0.84, 0.85), vec3(0.89, 0.89, 0.87), vec3(0.48, 0.68, 0.89), vec3(0.50, 0.75, 0.87),
	vec3(0.46, 0.60, 0.78), vec3(0.89, 0.60, 0.44), vec3(0.87, 0.84, 0.75), vec3(0.86, 0.89, 0.93),
	vec3(0.72, 0.88, 0.80), vec3(0.89, 0.75, 0.65)
};
const vec3 BOARD[8] = {
	vec3(1.0, 0.25, 0.55), vec3(0.20, 0.85, 1.0), vec3(1.0, 0.86, 0.15), vec3(0.95, 0.20, 0.22),
	vec3(0.35, 0.45, 1.0), vec3(0.30, 0.95, 0.50), vec3(1.0, 0.55, 0.15), vec3(0.80, 0.35, 1.0)
};

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 平涂的方块窗：bay × fl 一格，窗洞占 (wx, wy)，返回 0 墙 / 1 窗框 / 2 玻璃
float win_mask(vec2 m, float bay, float fl, float wx, float wy, out vec2 cell, out float gy) {
	vec2 q = vec2(m.x / bay, m.y / fl);
	cell = floor(q);
	vec2 f = fract(q);
	vec2 aa = fwidth(q) * 1.2;
	float gx = smoothstep(0.5 - wx * 0.5 - aa.x, 0.5 - wx * 0.5, f.x) * (1.0 - smoothstep(0.5 + wx * 0.5, 0.5 + wx * 0.5 + aa.x, f.x));
	float g2 = smoothstep(0.30 - aa.y, 0.30, f.y) * (1.0 - smoothstep(0.30 + wy, 0.30 + wy + aa.y, f.y));
	float fx = smoothstep(0.5 - wx * 0.5 - 0.06 - aa.x, 0.5 - wx * 0.5 - 0.06, f.x) * (1.0 - smoothstep(0.5 + wx * 0.5 + 0.06, 0.5 + wx * 0.5 + 0.06 + aa.x, f.x));
	float f2 = smoothstep(0.26 - aa.y, 0.26, f.y) * (1.0 - smoothstep(0.34 + wy, 0.34 + wy + aa.y, f.y));
	gy = (f.y - 0.30) / max(wy, 0.01);
	return max(fx * f2, 2.0 * gx * g2);
}

vec3 ny_style_color(int kind, int sty, vec2 m, float hh, out vec3 emit) {
	emit = vec3(0.0);
	vec3 base = PAL[clamp(sty, 0, 13)];
	vec3 col = base;
	bool glass = sty == 6 || sty == 7 || sty == 8;
	if (kind == 0) {
		if (glass) {
			// 玻璃幕墙：1.5 米一道竖梃、每 4 米一层（底下 0.9 米是层间带），玻璃两档 + 一面墙一两道斜扫的宽反光条
			// 远了（一格不到两三个像素）竖梃 / 层间带 / 亮格都淡成平均色，免得摩尔纹
			float fl = m.y / 4.0;
			float lod = clamp(max(fwidth(m.x / 1.5), fwidth(fl)) * 3.0 - 0.5, 0.0, 1.0);
			float band = step(fract(fl), 0.22);
			float mul = step(0.93, fract(m.x / 1.5));
			vec3 gl = base * 0.90;
			float s1 = fract((m.x * 0.62 + m.y * 0.38 + hh * 2.3) / 130.0);
			float streak = step(s1, 0.17) + step(abs(s1 - 0.25), 0.022);
			gl = mix(gl, mix(base, vec3(1.0), 0.42), clamp(streak, 0.0, 1.0) * 0.85);
			gl = mix(gl, gl * 1.12 + 0.04, step(0.82, hash2(floor(vec2(m.x / 1.5, fl)))) * 0.6 * (1.0 - lod));
			vec3 near_c = mix(mix(gl, base * 0.74 + vec3(0.07), band), vec3(0.86, 0.89, 0.93), mul);
			vec3 far_c = mix(gl, base * 0.74 + vec3(0.07), 0.22) * 0.93 + vec3(0.86, 0.89, 0.93) * 0.07;
			col = mix(near_c, far_c, lod);
		} else {
			bool esb = sty == 10;
			float bay = esb ? 2.4 : 3.3;
			float flh = (sty == 2 || sty == 3 || sty == 12 || sty == 13) ? 3.3 : 3.7;
			vec2 cell;
			float gy;
			float w = win_mask(m, bay, flh, esb ? 0.42 : 0.44, esb ? 0.62 : 0.52, cell, gy);
			float ok = step(4.6, m.y) * step(m.y, hh - 1.8);
			// 远了窗格小于六七个像素就开始淡成「墙 + 窗」的平均色，两个像素时淡完（不然一片摩尔纹）
			float lod = clamp(max(fwidth(m.x / bay), fwidth(m.y / flh)) * 3.0 - 0.45, 0.0, 1.0);
			vec3 gl = vec3(0.36, 0.50, 0.68);
			gl = mix(gl, vec3(0.54, 0.70, 0.87), step(0.55, gy));
			gl = mix(gl, vec3(0.64, 0.78, 0.91), step(0.86, hash2(cell)) * 0.8);
			vec3 frame = mix(vec3(0.89, 0.89, 0.87), base * 0.7, float(sty == 2 || sty == 3));
			col = mix(col, frame, step(0.5, w) * step(w, 1.5) * ok);
			col = mix(col, gl, step(1.5, w) * ok);
			// 帝国大厦：竖向的铝窗间墙（亮条）
			if (esb) col = mix(col, vec3(0.80, 0.82, 0.86), step(0.86, fract(m.x / bay)) * ok);
			vec3 avg = mix(base, vec3(0.47, 0.61, 0.78), esb ? 0.34 : 0.27);
			col = mix(col, mix(base, avg, ok), lod);
			// 底层店面：0.6~4.0 米一整条天蓝玻璃（上半截反天光、亮一档）+ 上面一道招牌色带
			float shop = step(0.6, m.y) * step(m.y, 3.9) * step(3.95, hh);
			vec2 sc = floor(vec2(m.x / 7.0, 0.0));
			float pier = step(0.88, fract(m.x / 7.0));
			col = mix(col, mix(mix(vec3(0.36, 0.49, 0.64), vec3(0.48, 0.64, 0.80), step(2.5, m.y)), base * 0.8, pier), shop);
			float sign_ = step(3.9, m.y) * step(m.y, 4.6) * step(3.95, hh);
			vec3 sgn = mix(base * 0.75, vec3(0.86, 0.22, 0.24), step(0.7, hash2(sc + 3.1)));
			col = mix(col, sgn, sign_);
			// 檐下一道深色线（屋顶边）
			col *= 1.0 - 0.18 * step(hh - 0.9, m.y);
		}
	} else if (kind == 1) {
		// 屋顶：浅灰沥青油毡 + 隐约的方格；水塔顶（褐）是木瓦，褐石楼的顶也走这一支，用暖褐、不要黑
		vec2 t = abs(fract(m / 6.0) - 0.5);
		col = mix(vec3(0.76, 0.77, 0.78), base, 0.25) * (1.0 - 0.05 * step(0.46, max(t.x, t.y)));
		if (sty == 3) col = vec3(0.58, 0.46, 0.38);
		if (sty == 11) col = base;
	} else if (kind == 2) {
		col = base * 0.9;
	} else if (kind == 4) {
		// 广告屏：黑边框 + 大色块 + 横条纹（像在滚动的字）；自发光，过 glow 阈值有一圈光
		vec3 bc = BOARD[clamp(sty, 0, 7)];
		float frame = 1.0 - step(0.35, m.x) * step(m.x, hh - 0.35) * step(0.35, m.y);
		float stripe = step(0.5, fract(m.y / 1.4 + floor(m.x / 5.0) * 0.37));
		float blockc = step(0.5, hash2(floor(vec2(m.x / 4.0, m.y / 3.0)) + float(sty)));
		vec3 c2 = mix(bc, mix(vec3(1.0), BOARD[(sty + 3) % 8], 0.5), blockc * 0.6);
		c2 = mix(c2, c2 * 0.55, stripe * 0.5);
		col = mix(c2, vec3(0.06, 0.06, 0.08), frame);
		emit = col * (1.0 - frame) * 1.25;
	} else if (kind == 5) {
		// 水塔桶：竖木条 + 三道铁箍
		col = vec3(0.60, 0.42, 0.30) * (0.9 + 0.1 * step(0.5, fract(m.x / 0.4)));
		float hoop = step(abs(fract(m.y / 1.5) - 0.5), 0.05);
		col = mix(col, vec3(0.28, 0.26, 0.26), hoop);
	} else if (kind == 6) {
		// 不锈钢：竖棱，亮暗两档
		col = base * (0.90 + 0.10 * step(0.5, fract(m.x / 1.2)));
	}
	return col;
}
