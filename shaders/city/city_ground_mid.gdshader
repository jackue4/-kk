shader_type spatial;
// 涩谷地面的手机档（2026-12-25，黑鲨 4S / Adreno 650 实测）。样子照 city_ground.gdshader，参数名一致，换上着色器就能用。只在兼容渲染器用。
// 原版在这台手机上一帧 55 毫秒，占整帧八成：十几次整数噪声、四段走不到的街区画法、二十来次按梯度取样，寄存器放不下就往内存倒。
// 保留：分区铺装和贴图（一处地面取一次）、路缘石、排水边沟、路边白线、盲道、斑马线、商店街前沿、夜里的店光。
// 改这里要守住：
//   · 大尺度的噪声（20 米以上）在顶点段算好插值过来，片元里不做噪声
//   · 贴图全部在分支外面用 texture() 取，各种铺装共用一个米数，导数处处连续。按梯度取样在这类显卡上慢几倍
//   · 除了坐标，一律 mediump
//   · 走不到的分支也收钱。街道分区（fitted）只有单机扩展地图用，放在 GND_ANY 后面，联机默认不带
// 对图工具 _tasks/perf/pf182_ground_pair.gd。改原版的配色时这里要跟着改。
render_mode ambient_light_disabled, cull_back, specular_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define HB_LITE
#define HB_REACH
#include "res://shaders/city/hb_air.gdshaderinc"
#include "res://shaders/city/hb_sun.gdshaderinc"

uniform sampler2DArray street_data : filter_linear, repeat_disable;
uniform sampler2D gcls : filter_nearest, repeat_disable;
uniform float half_n = 1024.0;
uniform float n_px = 2048.0;
uniform float period = 0.0;
uniform float pave_dim = 0.0;
uniform float spill = 0.0;
uniform float hb_rain = 0.0;
uniform float hb_lod = 0.0;

uniform sampler2DArray hb_book : filter_linear_mipmap_anisotropic, repeat_enable;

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

varying highp vec4 v_at;          // 街道图里的米数、贴图坐标
varying highp float v_y;
varying mediump vec2 v_big;       // 20 米级的深浅；第二份给夜里的店光

highp float h21(highp vec2 p) {
	highp uvec2 corner = uvec2(ivec2(floor(p)));
	highp uint seed = corner.x * 1664525u + corner.y * 1013904223u + 31337u;
	seed = 2246822519u * (seed ^ (seed >> 15u));
	seed = (seed ^ (seed >> 13u)) * 3266489917u;
	return float(seed >> 8u) * (1.0 / 16777216.0);
}
highp float vnoise(highp vec2 p) {
	highp vec2 i = floor(p);
	highp vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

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
	highp vec2 b = at * 0.045;
	v_big = vec2(vnoise(b) * 0.5 + vnoise(b * 2.07 + 3.1) * 0.3 + vnoise(b * 4.3 + 7.7) * 0.2, smoothstep(0.30, 0.62, vnoise(at * 0.11 + 5.0)));
}

float strip(mediump float d, mediump float radius, mediump float aa) {
	return (1.0 - smoothstep(radius - aa, radius + aa, abs(d))) * min(1.0, 1.2 * radius / aa);      // 线比像素细时按宽度淡掉
}

// 一格里几条线逐条算覆盖，和精简版同一份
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
	mediump vec2 dx = dFdx(p);
	mediump vec2 dy = dFdy(p);
	mediump float px = clamp(0.55 * (length(dx) + length(dy)), 0.003, 0.21);
	mediump float dist = length(VERTEX);
	mediump vec2 g = textureLod(street_data, vec3(v_at.zw, 0.0), 0.0).rg;
	int cls = int(textureLod(gcls, v_at.zw, 0.0).r * 255.0 + 0.5);
	// 覆盖率换算成离路沿的米数，和原版同一条；foot 是一个像素在这个方向上盖多宽
	mediump float curb_m = (g.x - 0.5) * 2.0;
	mediump float foot = max(fwidth(curb_m), 0.003);
	mediump float dbl = g.y * 8.0;
	mediump float road = clamp(curb_m / foot + 0.5, 0.0, 1.0);
	mediump float big = v_big.x;

	bool in_street = false;
	mediump vec3 zone = vec3(0.0);
	mediump float edge = -1.5;
	mediump float lane = 0.0;
	if (walk_lane_on > 0.5) {
		highp vec2 market_uv = (vec2(p.x, -p.y) - walk_rect.xy) / walk_rect.zw;
		in_street = all(greaterThan(market_uv, vec2(0.0))) && all(lessThan(market_uv, vec2(1.0)));
		if (in_street) {
			zone = textureLod(walk_lane, market_uv, 0.0).rgb;
			edge = (zone.r - 0.5) / 0.32;
			lane = smoothstep(-px, px, edge);
			road = max(road, lane);
		}
	}

	// ---- 选铺装。一个像素只取一层，路面和人行道的交界正好被路缘石盖住
	bool tar = curb_m > -0.1 || lane > 0.5;
	int layer = 0;
	if (!tar) {
		mediump float ward = h21((p + vec2(81.0, 66.0)) / 164.0);
		layer = ward < 0.32 ? 16 : (ward < 0.60 ? 19 : (ward < 0.84 ? 20 : 18));
		layer = cls == 2 ? (ward < 0.65 ? 17 : 58) : layer;
		layer = in_street ? 19 : layer;
		if (cls == 3) {
			layer = ward < 0.77 ? 24 : 55;
		}
		layer = cls == 4 ? 3 : layer;
	}

	// 取样在分支外面。SCN-12：颜色都画在贴图里，不再叠染色、颗粒和凹凸
	mediump vec3 col = texture(hb_book, vec3(p * (1.0 / 3.3), float(layer))).rgb;
	if (tar || cls != 3) {
		col *= 0.97 + 0.06 * big;
	} else {
		col *= mix(vec3(0.95, 0.97, 0.96), vec3(1.04, 1.02, 0.98), smoothstep(0.34, 0.66, big));
	}
	col = cls == 5 && !tar ? vec3(0.25, 0.35, 0.42) : col;

	// ---- 路沿：石面、排水沟、一道缝、路边白线一起算；人行道贴着路沿一条盲道
	mediump float k = 1.0 / foot;
	mediump vec4 half_w = vec4(0.10, 0.15, 0.018, 0.06);
	mediump vec4 line = clamp(min((half_w - abs(curb_m - vec4(-0.10, 0.15, 0.0, 0.55))) * k + 0.5, 2.0 * half_w * k), 0.0, 1.0);
	col = mix(col, vec3(0.835, 0.83, 0.81), line.x);
	col = mix(col, vec3(0.66, 0.665, 0.675), line.y);
	col *= 1.0 - 0.30 * line.z;
	col = mix(col, vec3(0.885, 0.89, 0.885), line.w);
	if (cls == 0 || cls == 2) {
		mediump float guide = clamp(min((0.125 - abs(curb_m + 0.445)) * k + 0.5, 0.25 * k), 0.0, 1.0);
		col = mix(col, vec3(0.93, 0.745, 0.27), guide);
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
		highp vec2 q = p - vec2(96.45, -14.58);
		mediump float r = length(q);
		if (r < 1.9) {
			mediump float ring = strip(r - 1.596, 0.031, px) + strip(r - 1.29, 0.027, px) + strip(r - 0.177, 0.051, px);
			mediump float sector = abs(fract(atan(q.y, q.x + 0.00001) * 1.27323954 + 1.0) - 0.5);
			mediump float tip = 0.415 + 0.766 * (1.0 - 2.0 * sector) * (1.0 - 2.0 * sector);
			mediump vec3 inlay = mix(vec3(0.284, 0.389, 0.461), vec3(0.953, 0.758, 0.539), 1.0 - smoothstep(tip - px, tip + px, r));
			inlay = mix(inlay, vec3(0.904, 0.843, 0.749), min(1.0, ring + strip(r - tip, 0.032, px)));
			col = mix(col, inlay * 0.98, 0.9 * (1.0 - smoothstep(1.743 - px, 1.743 + px, r)));
		}
	}

	col *= mix(vec3(0.80, 0.84, 0.91), vec3(1.0), smoothstep(0.0, 1.1, dbl));
	if (paint_on && dist < paint_far && curb_m > -0.36) {
		mediump float pc = road_paint(p, dx, dy, curb_m < 0.99) * (1.0 - smoothstep(paint_far * 0.9, paint_far, dist));
		col = mix(col, vec3(0.885, 0.89, 0.885), pc);
	}
	col *= 1.0 - pave_dim * (1.0 + 0.7 * road);      // SCN-12：沥青白天提亮了，夜里多压一档
	hb_solar_cut = hb_street_beam(p, v_y, -VERTEX.z);
	mediump vec3 shop = vec3(0.0);
	if (hb_center_on > 0.5) {
		mediump vec4 street = hb_at(p);
		col *= 1.0 - vec3(0.15, 0.12, 0.07) * street.g;
		shop = (vec3(1.0, 0.553, 0.245) * street.b + vec3(0.434, 0.73, 1.0) * street.a) * (0.012 + spill * 0.41);
	}
	mediump float wet = hb_rain * mix(0.44, 1.0, road) * (cls == 3 ? 0.15 : 1.0);
	col *= 1.0 - wet * 0.05;
	mediump float near_b = clamp(1.0 - dbl / 7.0, 0.0, 1.0);
	shop += vec3(1.0, 0.66, 0.35) * (near_b * near_b * v_big.y * spill);
	shop += (zone.g * vec3(1.0, 0.42, 0.14) + zone.b * vec3(0.06, 0.75, 1.0)) * (0.20 + 0.89 * spill);
	ALBEDO = col;
	EMISSION = col * shop * 0.52;      // 地面调亮以后灯光份额压回来，夜里不比原来亮
	ROUGHNESS = 1.0;
	AIR_END
	HB_CAP
}
