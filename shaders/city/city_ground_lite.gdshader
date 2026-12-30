shader_type spatial;
// PF-182 弱显卡档的涩谷地面。参数名和 city_ground.gdshader 一致，换上着色器就能用，没用到的参数引擎会忽略。只在兼容渲染器用。
// 保留：路面 / 人行道 / 草地的分区和贴图、路缘石、路边白线、盲道、斑马线和车道线、楼脚压暗、店面照到地上的光、远处楼影。
// 去掉：全部程序噪声、法线和粗糙度贴图、花园铺装细纹、积水、沥青裂缝和车辙。每像素取样从二十多次降到五六次。
// 颜色系数取自原版各段的平均效果，两份并排时整体明暗一致。改原版的配色时这里要跟着改。
// 2026-12-23 按 K20 逐段实测重写，画面不变，十字路口整帧 45.2 → 34.1 毫秒（分辨率倍率 1.0）。改这里要守住四条：
//   · 走不到的分支也收钱（一段 2 毫秒），所以街道分区那一支放在 GND_ANY 后面，联机默认图不带
//   · 除法贵：几条线并成一个 vec4，只除一次；行列用位运算
//   · 引擎自带的环境光和雾要 4～6 毫秒，这里自己算，数由 air() 抄来
//   · 除了坐标，一律 mediump。对图工具 _tasks/perf/pf182_ground_pair.gd
render_mode ambient_light_disabled, cull_back, specular_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define HB_LITE
#define HB_REACH
#include "res://shaders/city/hb_air.gdshaderinc"
#include "res://shaders/city/hb_sun.gdshaderinc"

uniform sampler2DArray street_data : filter_linear, repeat_disable;
#ifdef GND_ANY
uniform bool fitted = false;
uniform bool gmap_rgba = false;
#endif
uniform sampler2D gcls : filter_nearest, repeat_disable;
uniform float half_n = 1024.0;
uniform float n_px = 2048.0;
uniform float period = 0.0;
uniform float pave_dim = 0.0;
uniform float spill = 0.0;
uniform float hb_rain = 0.0;
uniform float hb_lod = 0.0;

uniform sampler2DArray hb_book : filter_linear_mipmap, repeat_enable;
uniform bool hb_stock = false;
uniform sampler2D hr_gnd : filter_linear_mipmap, repeat_enable;
uniform float hr_gnd_on = 0.0;       // SCN-12：只有草地用它分深浅，路面和铺装不取

uniform bool paint_on = false;
uniform sampler2D paint_idx : filter_nearest, repeat_disable;
uniform sampler2D paint_data : filter_nearest, repeat_disable;
uniform float paint_cell = 4.0;
uniform float paint_span = 960.0;
uniform int paint_grid = 480;
uniform vec4 paint_sz0;
uniform vec4 paint_sz1;
uniform vec4 paint_sz2;
uniform vec4 paint_sz3;
uniform float paint_far = 600.0;

uniform sampler2D walk_lane : filter_linear, repeat_disable;
uniform float walk_lane_on = 0.0;
uniform vec4 walk_rect = vec4(86.0, 6.0, 28.0, 56.0);
#include "res://shaders/city/hb_center.gdshaderinc"
#include "res://shaders/city/hb_projection.gdshaderinc"

varying highp vec4 v_at;        // 街道图里的米数、贴图坐标，都是位置的线性函数，在顶点段算好
varying highp float v_y;

void vertex() {
	highp vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_y = wp.y;
	if (hb_lod > 0.0) {
		bool fine = UV.x < 0.5;
		vec3 center = fine ? MODEL_MATRIX[3].xyz : vec3(UV.x - 2048.0, 0.0, UV.y);
		if ((fine || UV.x > 1024.0) && (fine != (distance(center, CAMERA_POSITION_WORLD) < hb_lod))) {
			VERTEX = vec3(0.0);
		}
	}
	highp vec2 at = wp.xz;
	if (period > 0.0) {
		highp vec2 np = MODEL_MATRIX[3].xz;
		at += (mod(np + period * 0.5, period) - period * 0.5) - np;
	}
	v_at = vec4(at, (at + half_n) / n_px);
}

// 和原版同一个整数哈希，街区选材才对得上。
float h21(highp vec2 p) {
	highp uvec2 corner = uvec2(ivec2(floor(p)));
	highp uint seed = corner.x * 1664525u + corner.y * 1013904223u + 31337u;
	seed = 2246822519u * (seed ^ (seed >> 15u));
	seed = (seed ^ (seed >> 13u)) * 3266489917u;
	return float(seed >> 8u) * (1.0 / 16777216.0);
}

float strip(mediump float d, mediump float radius, mediump float aa) {
	return (1.0 - smoothstep(radius - aa, radius + aa, abs(d))) * min(1.0, 1.2 * radius / aa);      // 线比像素细时按宽度淡掉
}

// 一格里几条线逐条算覆盖。取数的行列用位运算（paint_w 固定 1024），整数除法在手机显卡上要几十条指令。
// near_curb：离路沿一米内的细线不画，那条路边线和路沿自己的白线只隔十来厘米，会成双线
float road_paint(highp vec2 p, mediump vec2 dpx, mediump vec2 dpy, bool near_curb) {
	highp vec2 q = p + paint_span;
	if (period > 0.0) {
		q = mod(q, period);
	}
	highp ivec2 cell = clamp(ivec2(floor(q / paint_cell)), ivec2(0), ivec2(paint_grid - 1));
	mediump vec4 packed = texelFetch(paint_idx, cell, 0);
	int n = int(packed.a * 255.0 + 0.5);
	if (n == 0) {
		return 0.0;
	}
	highp ivec3 at = ivec3(packed.rgb * 255.0 + 0.5);
	highp int e = at.r + (at.g << 8) + (at.b << 16);
	mediump vec2 rel = q - (vec2(cell) + 0.5) * paint_cell;
	mediump float cov = 0.0;
	for (int k = 0; k < n; k++) {
		mediump vec4 m = texelFetch(paint_data, ivec2(e & 1023, e >> 10), 0);
		e++;
		// 方向向量的长度减一就是线型号。除法留到最后只做一次。
		mediump float len2 = dot(m.zw, m.zw);
		mediump float inv = inversesqrt(len2);
		mediump float mlen = len2 * inv;
		mediump vec2 u = m.zw * inv;
		mediump vec4 duo = mlen < 4.5 ? (mlen < 2.5 ? paint_sz0 : paint_sz1) : (mlen < 6.5 ? paint_sz2 : paint_sz3);      // 八种线型，两种一组
		mediump vec2 hs = abs(fract(mlen * 0.5) - 0.5) < 0.25 ? duo.xy : duo.zw;
		if (near_curb && min(hs.x, hs.y) < 0.1) {
			continue;
		}
		mediump vec2 d = rel - m.xy;
		mediump vec2 off = abs(vec2(dot(d, u), d.y * u.x - d.x * u.y));
		mediump vec2 f = vec2(abs(dot(dpx, u)) + abs(dot(dpy, u)), abs(dpx.y * u.x - dpx.x * u.y) + abs(dpy.y * u.x - dpy.x * u.y));
		mediump vec2 r = 1.0 / clamp(f, 0.002, 1.0);
		mediump vec2 hit = clamp(min((hs - off) * r + 0.5, 2.0 * hs * r), 0.0, 1.0);
		cov = max(cov, hit.x * hit.y);
		if (cov >= 1.0) {
			break;
		}
	}
	return cov;
}

void fragment() {
	highp vec2 p = v_at.xy;
	highp vec2 uv = v_at.zw;
	mediump vec2 dx = dFdx(p);
	mediump vec2 dy = dFdy(p);
	mediump float px = clamp(0.55 * (length(dx) + length(dy)), 0.003, 0.21);
	mediump float dist = length(VERTEX);
	highp float curb_h;
	mediump vec2 blind = vec2(0.445, 0.125);      // 盲道中线离路沿多远、半宽。没有街道分区的图贴着路沿画
	mediump float dbl;
	mediump float road;
	int cls = int(textureLod(gcls, uv, 0.0).r * 255.0 + 0.5);
	if (cls != 0 && cls != 2) {
		blind.y = 0.0;      // 没有街道分区的图只有人行道（0、2 类）有盲道，和完整版、中档一样
	}
#ifdef GND_ANY
	if (fitted) {
		highp vec2 coord = clamp(p + 960.0, vec2(0.0), vec2(1920.0));
		highp vec2 side = step(vec2(960.0), coord);
		highp vec2 g = textureLod(street_data, vec3((coord - side * 960.0 + 2.0) / 964.0, side.x + 2.0 * side.y), 0.0).rg;
		curb_h = (g.x * 255.0 - 128.0) * 0.04;
		blind = vec2(3.60, 0.167);
		dbl = g.y * 8.0;
		highp float r2 = dot(p, p);
		if (cls == 2 || cls == 1 || cls == 0 || cls == 6 || (cls == 3 && r2 < 13600.0)) {
			cls = curb_h > -4.12 ? 2 : 0;
		}
	} else {
		highp vec4 g4 = textureLod(street_data, vec3(uv, 0.0), 0.0);
		highp vec2 g = gmap_rgba ? g4.gb : g4.rg;
		dbl = g.y * 8.0;
		// 没有街道分区的旧数据只有覆盖率，换算成米只用来画路缘。
		curb_h = (g.x - 0.5) * 2.0;
	}
#else
	highp vec2 g = textureLod(street_data, vec3(uv, 0.0), 0.0).rg;
	dbl = g.y * 8.0;
	curb_h = (g.x - 0.5) * 2.0;
#endif
	mediump float curb_m = curb_h;
	// 一个像素在「离路沿」方向上盖多宽，路边的线都按它抗锯齿
	mediump float foot = max(fwidth(curb_h), 0.003);
	road = clamp(curb_h / foot + 0.5, 0.0, 1.0);

	bool in_street = false;
	mediump vec3 zone = vec3(0.0);
	mediump float edge = -1.5;
	if (walk_lane_on > 0.5) {
		highp vec2 market_uv = (vec2(p.x, -p.y) - walk_rect.xy) / walk_rect.zw;
		in_street = all(greaterThan(market_uv, vec2(0.0))) && all(lessThan(market_uv, vec2(1.0)));
		if (in_street) {
			zone = textureLod(walk_lane, market_uv, 0.0).rgb;
			edge = (zone.r - 0.5) / 0.32;
			road = max(road, smoothstep(-px, px, edge));
		}
	}

	// 一个像素只取一层：路面和人行道的交界正好被路缘石盖住，不需要两层混合。
	bool tar = road > 0.5;
	int layer = 0;
	highp float rate = 1.0 / 3.13;
	mediump vec3 col = vec3(0.459, 0.467, 0.49);
	if (!tar) {
		col = vec3(0.761, 0.749, 0.725);
		rate = 1.0 / 3.45;
		if (cls == 4) {
			layer = 3;
		} else if (in_street && cls != 3) {
			layer = 19;
		} else {
			mediump float ward = h21((p + vec2(81.0, 66.0)) / 164.0);
			if (cls == 3) {
				layer = ward < 0.77 ? 24 : 55;
				col = vec3(0.54, 0.70, 0.345);
				rate = 1.0 / 3.6;
			} else if (cls == 2) {
				layer = ward < 0.65 ? 17 : 58;
				rate = layer == 17 ? 1.0 / 3.1 : 1.0 / 3.45;
			} else {
				layer = ward < 0.32 ? 16 : (ward < 0.60 ? 19 : (ward < 0.84 ? 20 : 18));
				rate = layer == 16 ? 1.0 / 3.1 : 1.0 / 3.45;
			}
		}
	}
	if (hb_stock && cls != 5) {
		// 级数自己算，和按梯度取样的结果相同，这类显卡上按梯度取样要慢几倍。
		highp vec2 span = vec2(dot(dx, dx), dot(dy, dy)) + 1e-9;
		highp float texels = float(textureSize(hb_book, 0).x) * rate;
		// SCN-12：颜色都画在贴图里，不再叠染色
		col = textureLod(hb_book, vec3(p * rate, float(layer)), 0.5 * log2(max(span.x, span.y) * texels * texels)).rgb;
	}
	if (cls == 3 && !tar) {
		if (hr_gnd_on > 0.5) {
			mediump float big = clamp(0.5 + 2.4 * (textureLod(hr_gnd, p * 0.0113, 3.0).r - 0.5), 0.0, 1.0);
			col *= mix(vec3(0.95, 0.97, 0.96), vec3(1.04, 1.02, 0.98), big);
		}
	} else if (cls == 5 && !tar) {
		col = vec3(0.25, 0.35, 0.42);
	}

	if (in_street) {
		if (edge > -0.47) {
			mediump float along = smoothstep(17.54, 18.03, -p.y) * smoothstep(-59.83, -59.42, p.y);
			mediump float guide = max(0.24, along);
			col = mix(col, vec3(0.885, 0.89, 0.885), strip(edge - 0.33, 0.062, px) * along);
			col = mix(col, vec3(0.66, 0.665, 0.675), strip(edge - 0.09, 0.113, px) * guide);
			col = mix(col, vec3(0.835, 0.83, 0.81), strip(edge + 0.115, 0.10, px) * guide);
			col *= 1.0 - 0.30 * guide * strip(edge, 0.03, px);
		}
	} else if (abs(curb_m + 1.58) < 2.19 + foot) {
		// 石面、沟、缝、路边白线四条一起算，只除一次。按盖住像素的比例上色，远了自己淡掉，不断成虚线
		mediump float k = 1.0 / foot;
		mediump vec4 half_w = vec4(0.10, 0.15, 0.018, 0.06);
		mediump vec4 line = clamp(min((half_w - abs(vec4(curb_h) - vec4(-0.10, 0.15, 0.0, 0.55))) * k + 0.5, 2.0 * half_w * k), 0.0, 1.0);
		col = mix(col, vec3(0.835, 0.83, 0.81), line.x);
		col = mix(col, vec3(0.66, 0.665, 0.675), line.y);
		col *= 1.0 - 0.30 * line.z;
		col = mix(col, vec3(0.885, 0.89, 0.885), line.w);
		if (cls != 3) {
			col = mix(col, vec3(0.93, 0.745, 0.27), clamp(min((blind.y - abs(curb_h + blind.x)) * k + 0.5, 2.0 * blind.y * k), 0.0, 1.0));
		}
	}

	col *= mix(vec3(0.80, 0.84, 0.91), vec3(1.0), smoothstep(0.0, 1.1, dbl));
	if (paint_on && dist < paint_far && curb_m > -0.35) {
		mediump float cov = road_paint(p, dx, dy, curb_m < 0.99) * (1.0 - smoothstep(paint_far * 0.9, paint_far, dist));
		col = mix(col, vec3(0.885, 0.89, 0.885), cov);
	}
	col *= 1.0 - pave_dim * (1.0 + 0.7 * road);      // SCN-12：沥青白天提亮了，夜里多压一档
	hb_solar_cut = hb_street_beam(p, v_y, -VERTEX.z);
	mediump vec3 shop = vec3(0.0);
	if (hb_center_on > 0.5) {
		mediump vec4 street = hb_at(p);
		col *= 1.0 - vec3(0.15, 0.12, 0.07) * street.g;
		shop = (vec3(1.0, 0.553, 0.245) * street.b + vec3(0.434, 0.73, 1.0) * street.a) * (0.012 + spill * 0.41);
	}
	col *= 1.0 - hb_rain * mix(0.03, 0.05, road);
	mediump float near_b = clamp(1.0 - dbl / 7.0, 0.0, 1.0);
	shop += vec3(1.0, 0.66, 0.35) * near_b * near_b * 0.5 * spill;
	shop += (zone.g * vec3(1.0, 0.42, 0.14) + zone.b * vec3(0.06, 0.75, 1.0)) * (0.20 + 0.89 * spill);
	ALBEDO = col;
	EMISSION = col * shop * 0.52;      // 地面调亮以后灯光份额压回来，夜里不比原来亮
	ROUGHNESS = 1.0;
	AIR_END
	HB_CAP
}
