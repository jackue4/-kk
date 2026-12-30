// PF-182 弱显卡档的十字路口精品楼片元。city_lite.gd 用它换掉 hr_bldg.gdshaderinc 里的 fragment，参数、顶点段和 DK 接口都沿用。
// 一个像素最多取样三次：立面或招牌一次、材质底纹一次（只有实墙和屋面）、屋面接触影一次。
// 去掉：玻璃里的街景反射、斜光带、百叶细线、法线和粗糙度贴图、屋面卷材细纹。

// 走哪条分支只看楼号和层号，同一个三角形里处处一样，用 texture() 自动取级就行。按梯度取样在手机显卡上慢几倍，只留给折过 UV 的招牌和橱窗。
#include "res://shaders/city/hb_cap.gdshaderinc"
vec3 lite_pigment(vec3 pigment, highp vec2 at, int slot, float metres, float amount, float cover) {
	if (!hb_stock) {
		return pigment;
	}
	float k = 1.0 / metres;
	mediump vec4 dye = texture(hb_book, vec3(at * k, float(slot)));
	return mix(pigment, mix(pigment * clamp(2.0 * dye.a, 0.52, 1.61), dye.rgb, amount), cover);
}

void fragment() {
#ifdef DK_HIDE
	if (DK_HIDE_DISCARD) {
		discard;
	}
#endif
	int L = v_layer;
	float bid = float(v_id);
	float dist = length(VERTEX);
	vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	hb_solar_cut = 0.0;
	if (dot(wn, hb_beam.xyz) > 0.015 && L < 13) {
		hb_solar_cut = hb_street_beam(v_wp.xz + wn.xz * 2.4, v_wp.y, -VERTEX.z);
	}
	mediump vec3 tint = COLOR.rgb;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 aa = abs(dx) + abs(dy) + 0.001;
	highp vec2 at = abs(wn.y) < 0.64 ? vec2(v_wp.x * wn.z - v_wp.z * wn.x, -v_wp.y) : v_wp.xz;
	vec4 B0 = texelFetch(bdata, ivec2(v_id % 256, (v_id / 256) * 3), 0);
	float base = B0.x;
	float top = max(B0.y, base + 4.0);
	float nightk = clamp(m_lit_win / 0.22, 0.0, 1.0);
	mediump vec3 alb = tint;
	mediump vec3 emit = vec3(0.0);
	if (L < 24) {
		int kind = L - 16;
		bool shop_x = L >= 16;
		mediump vec4 t;
		if (shop_x && shop_on) {
			int style = kind == 0 ? 1 : (kind == 1 ? 7 : (kind == 2 ? 0 : (kind == 3 ? 10 : (kind == 4 ? 2 : (kind == 5 ? 5 : (kind == 6 ? 6 : 3))))));
			vec2 cover = vec2(0.5, 1.0);
			t = texture(shop_tex, vec3(UV * cover, float(style)));
		} else {
			int Lt = shop_x ? 10 : L;
			t = trim_on > 0.5 ? texture(hr_trim, vec3(UV, float(Lt))) : hr_flat(Lt, UV, aa);
		}
		if (shop_x) {
			L = 10;
		}
		if (L == 6 || L == 7) {
			t = hr_far_mullion(t, UV, aa, L == 6);
		}
		alb = t.rgb * tint;
		if (L >= 6 && L <= 9) {
			float fl = dot(t.rgb, vec3(0.30, 0.59, 0.11));
			alb = mix(t.rgb, vec3(1.0) - (vec3(1.0) - t.rgb) * 0.55, frame_lift * smoothstep(0.80, 0.40, fl)) * tint;
		}
		if (L >= 6 && L <= 10) {
			float gm = clamp(t.a, 0.0, 1.0);
			vec2 cell = floor(UV);
			float hc = hr_h3(vec3(cell, bid + 0.5));
			float hf = clamp((v_wp.y - base) / (top - base), 0.0, 1.0);
			mediump vec3 gfl = mix(vec3(0.62, 0.74, 0.90), m_glass_flat.rgb, m_glass_flat.a);
			float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			fres *= fres;
			mediump vec3 g_hi = mix(gfl, vec3(0.92, 0.96, 1.0) * max(max(gfl.r, gfl.g), gfl.b) / 0.92, 0.55);
			float vg = clamp(hf * 0.85 + fres * 0.55 + (hc - 0.5) * 0.10, 0.0, 1.0);
			mediump vec3 refl = mix(gfl, mix(gfl * vec3(0.74, 0.84, 0.92), g_hi, smoothstep(0.05, 0.95, vg)), glass_paint);
			vec3 ray = vec3(0.0, (v_wp.y - CAMERA_POSITION_WORLD.y) / max(dist, 0.5), 0.0);
			refl = hb_mirror(v_wp, ray, refl, fres, smoothstep(0.02, 0.38, m_lit_win), dist);
			refl = refl * mix(vec3(0.83, 0.88, 0.93), vec3(0.64, 0.70, 0.75), nightk) + vec3(0.09, 0.108, 0.132) * fres;
			float see = glass_see * (1.0 - fres) * (L == 10 ? 1.0 : 0.87);
			mediump vec3 day = mix(refl, clamp(t.rgb * 1.22, vec3(0.0), vec3(1.0)), see) * mix(0.95, 1.04, hc);
			if (L == 10) {
				mediump vec3 interior = t.rgb * tint;
				mediump vec3 room = t.rgb * vec3(1.0, 0.93, 0.82);
				int tile = kind == 2 ? 2 : (kind == 4 ? 0 : (kind == 7 ? 3 : -1));
				if (walk_on && tile >= 0 && hr_h3(vec3(bid, 3.1, 7.7)) < 0.73) {
					room = textureGrad(walk_shop, walk_tile(tile, fract(UV)), dx * 0.488, dy * 0.488).rgb;
					interior = room * vec3(0.94, 0.96, 1.0);
				}
				alb = mix(alb, mix(mix(interior, refl, 0.10 + 0.31 * fres), room, 0.6 * nightk), gm);
				emit = room * room * shop_glow * mix(0.29, 0.76, nightk) * gm;
			} else {
				alb = mix(alb, day, gm);
				if (m_lit_win > 0.001) {
					float lh;
					float o = hr_lamp(cell, bid, m_lit_win, max(aa.x, aa.y), lh) * gm;
					mediump vec3 lamp = fract(lh * 91.3) < 0.62 ? m_win_a : m_win_b;
					mediump vec3 room = lamp * (0.45 + 0.55 * dot(t.rgb, vec3(0.30, 0.59, 0.11))) * mix(1.0, 0.45, fract(UV.y));
					alb = mix(alb, room, 0.85 * o);
					emit = room * room * m_win_glow * o;
				}
			}
		} else if (L == 15) {
#ifndef HB_SOLID
			if (t.a < 0.5) {
				discard;
			}
#endif
		} else if (L == 11 || L == 12) {
			alb = mix(alb, (vec3(1.0) - (vec3(1.0) - t.rgb) * 0.62) * tint, frame_lift);
		} else if (L == 14) {
			if (fract(UV.y) * 16.0 >= 14.0) {
				emit = alb * alb * t.a * mix(0.35, 1.5, nightk);
			}
		}
		alb *= mix(m_grad_lo, m_grad_hi, smoothstep(0.0, m_grad_h, v_wp.y - base));
		if (L < 6) {
			int k = L == 0 ? 4 : (L == 1 ? 6 : (L == 2 ? 38 : (L == 3 ? 54 : (L == 4 ? 52 : 14))));
			if (L == 1 && mod(bid, 3.0) <= 1.0) { k = 5; }
			if (L == 0 && mod(bid, 2.0) < 1.0) { k = 10; }
			if (L == 4 && mod(bid, 4.0) < 1.0) { k = 9; }
			alb = lite_pigment(alb, at, k, hb_course(k), L == 1 ? 0.79 : 0.52, 0.98);
		} else if (L == 12) {
			alb = lite_pigment(alb, at, 3, 4.91, 0.6, 0.82);
			if (wn.y > 0.89) {
				if (v_wp.y >= top + 0.7) {
					alb *= vec3(0.96, 0.98, 1.0);
				} else if (hb_center_on > 0.5) {
					float family = fract(bid * 0.61803399 + 0.205);
					alb *= (vec3(0.97, 0.98, 0.99) - vec3(0.30, 0.27, 0.22) * hb_at(v_wp.xz).g)
						* mix(vec3(0.88, 0.95, 0.98), vec3(0.98, 0.965, 0.935), step(0.4, family));
				}
			}
		}
#ifndef HB_SOLID
	} else if (L >= 100 && L <= 105) {
		mediump vec4 s = vec4(0.92, 0.90, 0.86, 1.0);
		if (sign_on > 0.5) {
			s = hb_print((L - 100) / 2, UV, dx, dy);
		}
		if (s.a < 0.5) {
			discard;
		}
		alb = s.rgb * tint;
		if (L == 100 || L == 102 || L == 104) {
			float ck = UV.y < 0.5 ? 1.0 : (UV.y < 0.75 ? 0.7 : (UV.x < 0.5 ? 1.0 : (UV.y < 0.875 ? 1.0 : 0.45)));
			if (L == 104) {
				ck = UV.y < 0.75 ? 1.0 : (UV.y < 0.875 ? 0.9 : 0.4);
			}
			emit = alb * alb * m_sign_glow * ck * mix(0.6, 1.25, nightk);
		}
#endif
	} else if (L >= 106 && L <= 115 && walk_on) {
		if (L <= 109) {
			mediump vec3 art = textureGrad(walk_shop, walk_tile(L - 106, UV), dx * 0.488, dy * 0.488).rgb;
			alb = art * 0.90;
			emit = art * art * mix(srgb_in ? 0.58 : 0.76, 0.84, nightk);
		} else if (L <= 111) {
			alb = textureGrad(walk_sign, UV, dx, dy).rgb * tint;
			if (L == 110) {
				emit = alb * alb * mix(srgb_in ? 0.28 : 0.46, 0.91, nightk);
			}
		} else {
			alb = textureGrad(walk_poster, walk_tile(L - 112, UV), dx * 0.488, dy * 0.488).rgb * tint;
			emit = alb * alb * mix(0.19, 0.72, nightk);
		}
	} else if (L == 201) {
		emit = tint * tint * mix(0.45, 1.6, nightk);
	}
	if (L == 14 || L == 200) {
		float dim = 1.0 - smoothstep(0.14, 0.50, max(alb.r, max(alb.g, alb.b)));
		alb = mix(alb, alb * 0.5 + vec3(0.24, 0.28, 0.35), dim);
	}
	alb *= mix(vec3(0.30, 0.36, 0.48), vec3(1.0), COLOR.a);
	ALBEDO = srgb_in ? pow(max(alb, vec3(0.0)), vec3(2.2)) : alb;
	EMISSION = emit;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	HB_CAP
}
