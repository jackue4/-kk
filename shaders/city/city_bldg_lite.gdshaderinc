// PF-182 弱显卡档的楼面片元。city_lite.gd 用它换掉 city_bldg.gdshaderinc 里的 fragment，前面的参数、顶点段和 DK 接口都沿用。
// 一栋楼里不变的量（楼表、选材、配色、屋顶色）放在顶点段算一次，每像素只留：墙面材质一次取样、窗格一次、底层店面和招牌各一次。
// 去掉：反射光线步进、玻璃里的街景、法线和粗糙度贴图、程序噪声、屋面卷材的细纹。
// 完好的楼只有外墙和屋顶，楼板、内墙、断面那几支只编进挨过打的楼（DK_HIDE / DK_QUAD）：用不到的代码在 Adreno 上照样拖慢每个像素。
// 2026-12-26 黑鲨 4S 逐项实测（442 MHz，原始分辨率）：删掉用不到的分支、墙和屋顶共用一次取样、每面墙不变的随机数挪到顶点段、
// 不在片元里问贴图尺寸，合起来四处街景各省 1.0、2.2、2.8、1.4 毫秒（原来一帧 20-22 毫秒，运行 r3-vary10）。先算坐标再集中取样的写法试过，慢 1.3-3.9 毫秒。
// 窗格位置、层高、店铺分配和招牌内容与完整版用同一套公式，楼被打穿后体素面和完整楼面仍然接得上。

#include "res://shaders/city/hb_cap.gdshaderinc"
float lite_amount(int slot) {
	return slot == 5 || slot == 6 ? 0.86 : (slot == 8 ? 0.6 : 0.68);
}

vec3 lite_dye(vec3 pigment, mediump vec4 dye, float amount) {
	return hb_stock ? mix(pigment * clamp(2.0 * dye.a, 0.52, 1.61), dye.rgb, amount) : pigment;
}

void fragment() {
#ifdef DK_QUAD
	if (DK_FALL_CLIP) {
		discard;
	}
	int f_id = dk_bid_at(dk_wp - dk_n * 0.5);
	if (f_id == 0) {
		f_id = dk_bid_at(dk_wp + dk_n * 0.5);
	}
	int f_kind = dk_kind;
	highp vec3 p = dk_wp;
	vec3 n = normalize(dk_n);
	vec4 l_a;
	vec4 l_c;
	vec4 l_g;
	vec4 l_s;
	vec3 l_r;
	lite_row(f_id, l_a, l_c, l_g, l_s, l_r);
	vec4 l_t = lite_trim(l_a, l_c, n);
	int l_band = lite_band(f_id);
#else
#ifdef DK_HIDE
	if (DK_HIDE_DISCARD) {
		discard;
	}
#endif
	int f_id = v_id;
	int f_kind = v_kind;
	highp vec3 p = v_lp;
	vec3 n = normalize(v_ln);
	vec4 l_a = v_la;
	vec4 l_c = v_lc;
	vec4 l_g = v_lg;
	vec4 l_s = v_ls;
	vec3 l_r = v_lr;
	vec4 l_t = v_lt;
	int l_band = v_lband;
#endif
	float dist = length(VERTEX);
	hb_solar_cut = 0.0;
	if (dot(n, hb_beam.xyz) > 0.015 && f_kind < 2) {
		hb_solar_cut = hb_street_beam(p.xz + n.xz * 2.4, p.y, -VERTEX.z);
	}
	mediump vec3 alb = l_c.rgb;
	mediump vec3 emit = vec3(0.0);
	bool wall = abs(n.y) < 0.64;
	highp vec2 at = wall ? vec2(p.x * n.z - p.z * n.x, -p.y) : p.xz;
	bool face = f_kind == 0 && abs(n.y) < 0.5;      // 外墙
	// 选材：外墙按楼层分上下两种，屋顶一种；断面、楼板、内墙是固定的
	float at_floor = floor((p.y - (l_a.x + 1.0)) / l_a.y);
	int slot = int((face ? (at_floor < l_g.a - 0.5 || (l_c.a < 21.0 && at_floor < 0.5) ? l_s.y : l_s.x) : l_s.z) + 0.5);
	float metres = face ? hb_course(slot) : (slot == 38 ? 4.4 : 5.5);
#if defined(DK_QUAD) || defined(DK_HIDE)
	if (f_kind > 1) {
		slot = f_kind == 2 ? (n.y > 0.5 ? 20 : 7) : 3;
		metres = 2.48;
	}
#endif
	mediump vec4 dye = texture(hb_book, vec3(at / metres, float(slot)));

	if (face) {
		float seed = l_a.w;
		float high = l_c.a;
		float fh = l_a.y;
		int style0 = int(l_a.z + 0.5);
		int style = style0;
		highp float u = abs(n.x) > 0.5 ? p.z * sign(n.x) : -p.x * sign(n.z);
		highp float v = p.y - (l_a.x + 1.0);
		float fi = floor(v / fh);
		float fv = fract(v / fh);
		vec2 d_u = vec2(dFdx(u), dFdy(u));
		vec2 d_v = vec2(dFdx(v), dFdy(v)) / fh;
		float aau = abs(d_u.x) + abs(d_u.y);
		float aav = abs(d_v.x) + abs(d_v.y);
		mediump vec3 col = l_c.rgb;
		bool foot = fi < l_g.a - 0.5;
		if (foot && fi >= 0.5) {
			style = 1;
			col = mix(col, vec3(0.86, 0.82, 0.76), 0.55) * 0.96;
		}
		if (cu_on > 0.5) {
			col = lite_dye(col, dye, lite_amount(slot));
		}
		// 玻璃：天和对面楼的两段色，代替沿反射方向取样。墙是竖直的，反射方向的高低就是视线的高低。
		float look = (p.y - CAMERA_POSITION_WORLD.y) / max(dist, 0.5);
		float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		fres *= fres;
		float above = smoothstep(0.10, 0.26, look + 0.16 * abs(fract(u * 0.043 + seed * 7.3) - 0.5));
		mediump vec3 opposite = mix(vec3(0.57, 0.74, 0.89), vec3(0.66, 0.81, 0.93), smoothstep(-0.10, 0.32, look));      // SCN-12：和 hb_mirror 同一组颜色
		mediump vec3 sky = mix(vec3(0.72, 0.89, 0.99), vec3(0.36, 0.65, 0.93), smoothstep(-0.025, 0.68, look));
		mediump vec3 tone = l_g.rgb * mix(0.92, 1.10, clamp(v / max(high, 12.0), 0.0, 1.0));
		float dusk = smoothstep(0.02, 0.38, m_lit_win);
		mediump vec3 refl = mix(tone * mix(1.0, 1.07, above), mix(opposite, sky, above), 0.70 - 0.40 * dusk) + 0.10 * fres;
		refl = mix(refl, refl * vec3(0.255, 0.31, 0.43), dusk);
		mediump vec3 pane = mix(refl * 0.95, vec3(0.05, 0.04, 0.0) + refl * vec3(0.70, 0.78, 0.90), 0.22 * (1.0 - fres));

		float bay = style == style0 ? l_s.w : mix(2.6, 3.6, h11(seed * 3.0));
		highp float bu = u / bay;
		float cu = fract(bu);
		float near_k = 1.0 - smoothstep(95.0, 150.0, dist);
		float glass_k;      // 这一点是不是窗
		mediump vec3 body = col;
		if (style == 0) {
			float span = 1.0 - smoothstep(0.12 - aav, 0.12 + aav, fv);
			float mull = band(cu, 0.03, aau / bay) * near_k + 0.07 * (1.0 - near_k);
			body = mix(vec3(0.84, 0.86, 0.88), mix(col, vec3(0.78, 0.80, 0.82), 0.6) * 0.95, span);
			glass_k = (1.0 - span) * (1.0 - mull);
		} else if (style == 2) {
			glass_k = smoothstep(0.30 - aav, 0.30 + aav, fv) * (1.0 - smoothstep(0.88 - aav, 0.88 + aav, fv));
			body = col * 0.985;
		} else if (style == 4) {
			float slab = 1.0 - smoothstep(0.08 - aav, 0.08 + aav, fv);
			float fin = mix(0.36, band(fract(u / 0.75), 0.18, aau / 0.75), near_k);
			body = mix(col, col * 0.84, slab * (1.0 - fin));
			glass_k = (1.0 - fin) * (1.0 - slab);
		} else {
			float ww = style == 3 ? 0.42 : 0.55;
			float ab = aau / bay;
			float wx = smoothstep(0.5 - ww * 0.5 - ab, 0.5 - ww * 0.5 + ab, cu) * (1.0 - smoothstep(0.5 + ww * 0.5 - ab, 0.5 + ww * 0.5 + ab, cu));
			float wy = smoothstep(0.23 - aav, 0.23 + aav, fv) * (1.0 - smoothstep(0.85 - aav, 0.85 + aav, fv));
			glass_k = wx * wy;
			body = col * 0.985;
		}
		// 窗格贴图：一格一张，远了只留平均色。
		highp vec2 cell = vec2(floor(bu), fi);
		float hv = h21(cell + seed * 31.0);
		mediump vec3 win = pane * 0.95;      // 远处没有窗框贴图，压到近处带框时的平均深浅
		float lit = 0.0;
		mediump vec3 lamp = vec3(0.0);
		if (near_k > 0.0 && front_on > 0.5 && fi > -0.5) {
			vec2 f;
			vec2 span_f;
			int layer;
			int i;
			if (style == 0 || style == 4) {
				layer = 15;
				i = hv < 0.55 ? (int(hv * 20.0) % 2) * 4 : int(hv * 7.99);
				f = vec2(1.0 - cu, 1.0 - fv);
				span_f = vec2(bay, 1.0);
			} else if (style == 2) {
				layer = 14;
				i = int(hv * 7.99);
				f = vec2(1.0 - cu, 1.0 - (fv - 0.30) / 0.58);
				span_f = vec2(bay, 0.58);
			} else {
				float w3 = (style == 3 ? 0.42 : 0.55) + 0.10;
				int id3 = int(h11(seed * 87.0) * 3.99) + 4 * int(fract(hv * 19.3) * 3.99);
				layer = 12 + id3 / 8;
				i = id3 % 8;
				f = vec2(1.0 - (cu - 0.5 + w3 * 0.5) / w3, 1.0 - (fv - 0.17) / 0.71);
				span_f = vec2(bay * w3, 0.71);
				float in3 = step(0.0, f.x) * step(f.x, 1.0) * step(0.0, f.y) * step(f.y, 1.0);
				glass_k = mix(glass_k, in3, near_k);
			}
			if (glass_k > 0.002) {
				mediump vec4 t = front_cell(layer, i, f, vec2(d_u.x, d_v.x) / span_f, vec2(d_u.y, d_v.y) / span_f);
				float ga = clamp((t.a - 0.2) / 0.8, 0.0, 1.0);
				// 和 front_put 同一条式子
				mediump vec3 day = t.rgb * mix(vec3(1.0), clamp(tone * vec3(1.61, 1.35, 1.11), vec3(0.25), vec3(1.25)) * (vec3(0.605, 0.70, 0.714) + vec3(0.75, 0.41, 0.325) * tone), ga);
				day = mix(day, pane, 0.55 + 0.29 * smoothstep(0.02, 0.58, ga));
				win = mix(win, day, near_k);
				lit = ga;
			}
		}
		alb = mix(body, win, glass_k);
		emit = refl * refl * 0.04 * glass_k * (1.0 - dusk);
		if (m_lit_win > 0.001) {
			float lh;
			float on = win_lamp(u, bay, fi, seed, m_lit_win, aau, lh) * glass_k * mix(1.0, lit, near_k);
			lamp = mix(m_win_a, m_win_b, step(0.84, fract(lh * 61.7 + 0.3))) * mix(0.45, 0.9, fv);
			alb = mix(alb, lamp, 0.85 * on);
			emit += lamp * lamp * m_win_glow * 0.7 * on;
		}
		// 底层店面。坡上每格店面有自己的地坪（hb_sill，SCN-11）：平地上的楼 l_band 高位是 0，不多取样
		float sill = 0.0;
		vec4 sides = vec4(0.0);
		float rise = float(l_band >> 8) * 0.1;
		if (front_on > 0.5 && v > -0.6 && v < fh * (1.0 + ceil(rise / fh))) {
			sides = texelFetch(bdata, ivec2(f_id % 256, l_band & 255), 0);
			if (rise > 0.0) {
				sill = hb_sill(bdata, texelFetch(bdata, ivec2(f_id % 256, (f_id / 256) * 3 + 2), 0), sides, p.xz, n.xz);
			}
		}
		float v_s = v - sill;
		float v_h = hb_shop_h(sill, fh);
		if (v_s < v_h && v_s > -0.6 && has_shop(style, seed)) {
			vec4 shop = vec4(fract(u / 7.8), h21(vec2(floor(u / 7.8), 3.0) + seed * 5.0), h21(vec2(floor(u / 7.8), 9.0) + seed * 3.0), 7.8);
			if (front_on > 0.5) {
				hb_trade(shop, f_id, sides, p.xz, n.xz);
			}
			float sv = clamp(v_s / v_h, 0.0, 1.0);
			float su = shop.x;
			float pil = band(su, 0.022, aau / shop.w);
			float sof = smoothstep(0.70, 0.71, sv) * (1.0 - smoothstep(0.77, 0.78, sv));
			float sb = smoothstep(0.775, 0.785, sv) * (1.0 - smoothstep(0.975, 0.985, sv));
			vec2 f_dx = vec2(d_u.x / (shop.w * 0.956), d_v.x / 0.69);
			vec2 f_dy = vec2(d_u.y / (shop.w * 0.956), d_v.y / 0.69);
			if (sv < 0.71 && front_on > 0.5) {
				mediump vec4 ft = shop_tex(shop.y, su, sv, f_dx, f_dy);
				float sk = smoothstep(0.015, 0.025, sv) * (1.0 - pil);
				alb = col * mix(1.0, 0.9, pil);
				emit = vec3(0.0);
				front_put(ft, vec4(tone, 1.0), step(0.02, m_lit_win), vec3(0.0), m_win_glow * 0.81, front_glow, sk, alb, emit);
				alb = mix(alb, refl, (0.09 + 0.24 * fres) * smoothstep(0.29, 0.89, ft.a) * sk);
				alb *= 1.0 - 0.28 * sk * smoothstep(0.655, 0.70, sv);
			}
			alb = mix(alb, mix(col, vec3(0.52, 0.58, 0.70), 0.45), sof);
			emit *= 1.0 - sof;
			if (sb > 0.0) {
				int k = shop_sign(shop.y, shop.z);
				float sx = clamp((su - 0.03) / 0.94, 0.0, 1.0);
				float sy = clamp((sv - 0.78) / 0.20, 0.0, 1.0);
				mediump vec3 sc = front_on > 0.5 ? hb_letter(k, sx, sy, f_dx, f_dy)
						: texture(signs, vec2((float(k % 4) + 1.0 - sx) / 4.0, (float(k / 4) + 1.0 - sy) / 32.0)).rgb;
				float edge = 1.0 - step(0.03, su) * step(su, 0.97);
				sc = mix(sc, vec3(0.55, 0.56, 0.58), edge);
				alb = mix(alb, sc, sb);
				emit = mix(emit, sc * sc * m_sign_glow * (1.0 - edge), sb);
			}
		}
		if (sill > 0.05 && has_shop(style, seed) && (v_s < 0.0 || (v_s > v_h && v < fh * ceil(sill / fh + 0.75) - 0.02))) {
			alb = v_s < 0.0 ? mix(col, vec3(0.78, 0.77, 0.75), 0.55) * (v_s > -0.12 ? 1.04 : 0.90) : col * 0.97;
			emit = vec3(0.0);
		}
		alb *= mix(m_grad_lo, m_grad_hi, smoothstep(0.0, m_grad_h, v));
		if (cu_on > 0.5) {
			if (cu_mech(style0, high, fi, seed) > 0.5) {
				alb = vec3(0.66, 0.72, 0.80);
				emit = vec3(0.0);
			}
			// 女儿墙和压顶
			float pv = high - 1.0 - v;
			if (high > 9.0 && pv < 1.3 && pv > -0.05) {
				if (pv < 1.1) {
					alb = l_t.rgb * (pv < 0.14 ? 1.0 : 0.94);
					emit = vec3(0.0);
				} else {
					alb *= 0.86;
				}
			}
			alb *= mix(vec3(0.90, 0.92, 0.95), vec3(1.0), smoothstep(-1.0, 1.5, v));
			alb *= l_t.a;
		}
		if (v < 28.0) {
			hb_wall(alb, emit, p, n, v, dusk);
		}
		if (v < -0.2) {
			alb = col * 0.76;
			emit = vec3(0.0);
		}
#if defined(DK_QUAD) || defined(DK_HIDE)
	} else if (f_kind < 2) {
#else
	} else {
#endif
		alb = lite_dye(l_r, dye, 0.42);
		// 屋面分格缝，远了自己淡掉。
		vec2 cells = p.xz * vec2(0.159, 0.304);
		vec2 aa = max(fwidth(cells), vec2(0.0001));
		vec2 seam = 1.0 - smoothstep(vec2(0.003), aa + 0.009, abs(fract(cells) - 0.5));
		float grout = max(seam.x, seam.y) * (1.0 - smoothstep(0.08, 0.31, max(aa.x, aa.y)));
		alb *= 0.985 - 0.05 * grout;
		if (hb_center_on > 0.5) {
			alb *= vec3(0.985, 0.998, 1.01) - vec3(0.30, 0.27, 0.22) * hb_at(p.xz).g;
		}
#if defined(DK_QUAD) || defined(DK_HIDE)
	} else if (f_kind == 2) {
		if (n.y > 0.5) {
			alb = lite_dye(vec3(0.58, 0.55, 0.50), dye, 0.38);
		} else if (n.y < -0.5) {
			alb = vec3(0.82, 0.82, 0.80);
			vec2 f = fract(vec2(p.x / 2.4, p.z / 3.0));
			emit = vec3(1.0, 0.98, 0.92) * step(0.38, f.x) * step(f.x, 0.62) * step(0.15, f.y) * step(f.y, 0.85) * ceil_glow;
		} else {
			alb = lite_dye(vec3(0.72, 0.70, 0.66), dye, 0.38);
		}
	} else {
		alb = lite_dye(vec3(0.65, 0.64, 0.62), dye, 0.38);
#endif
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = alb;      // 兼容渲染器里颜色本来就按屏幕色给
#else
	ALBEDO = srgb_in ? pow(max(alb, vec3(0.0)), vec3(2.2)) : alb;
#endif
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = emit;
	HB_CAP
}
