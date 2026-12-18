shader_type spatial;
// TT-01 东京铁塔一带的地面（夜，雨后）：按烘好的地类图上色，走游戏的两段式三渲二光照（cel_light），夜里的光靠两样：
// · 环境光 = 暗部的紫（tt_level 的 _cel_env），月光从左上来
// · 烘好的「地面光」贴图 glow（路灯光斑、店面 / 霓虹溢光、铁塔脚下的橙光）：当自发光加，颜色乘一点地面固有色；
//   沥青是湿的：顺着视线往远处再采几下 glow = 远处的霓虹倒在路面上的影子（硬边），水洼里再映一点粉天
// 核心 1 米 RGBA：R 地类（0 空地 1 水 3 道路 4 铁路 5 桥 6 建筑 8 沙滩；12-11 草地清空，2 / 7 没有了）、
//   G 路的距离场（128 = 路边、路里更大、±8 米）、B 石板广场的距离场、A 车行路范围（园路没有路缘 / 盲道 / 边线）
// paint_tex 0.5 米一格：路面标线的距离场（±1 米）。线、路缘、盲道都从距离场算，近看是锐利的
// 外圈 16 米 L8：0 城区、1 东京湾
render_mode cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform sampler2D cls_l : filter_linear, repeat_disable;
uniform sampler2D glow_tex : filter_linear, repeat_disable;
uniform sampler2D paint_tex : filter_linear, repeat_disable;
uniform vec2 org = vec2(-512.0);
uniform vec2 size_m = vec2(1024.0);
uniform bool core = true;
uniform bool srgb_in = true;
uniform float glow_k = 1.0;
uniform float wet_k = 1.0;            // 湿路面的倒影
uniform vec3 arena = vec3(-215.0, 235.0, 44.0);      // 中央擂台：x、z、半径
uniform vec4 boss = vec4(81.0, -1.4, 88.0, -0.97);      // 铁塔 Boss 场：x、z、半径、铁塔的朝向（弧度）
uniform vec2 tower_dir = vec2(0.78, -0.62);          // 擂台 → 铁塔（正对铁塔的大街）
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying vec3 v_n;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = NORMAL;
}

float fbm(vec2 p) {
	return texture(noise_tex, p * 0.031).r;
}

uint pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}

float h2(vec2 c) {
	ivec2 i = ivec2(floor(c));
	return float(pcg(uint(i.x) * 73856093u ^ pcg(uint(i.y) + 19349663u)) & 0xFFFFFFu) / 16777215.0;
}

// 砖缝：格子 s 米、缝宽 w 米、px = 一个像素多少米。远了自己淡掉（不出摩尔纹）
float joints(vec2 p, vec2 s, float w, float px) {
	vec2 d = (0.5 - abs(fract(p / s) - 0.5)) * s;
	float e = min(d.x, d.y);
	return (1.0 - smoothstep(w, w + px, e)) * clamp(1.6 - px * 5.0 / min(s.x, s.y), 0.0, 1.0);
}

float aastep(float e, float x, float px) {
	return smoothstep(e - px * 0.5, e + px * 0.5, x);
}

float band(float a, float b, float x, float px) {
	return aastep(a, x, px) * (1.0 - aastep(b, x, px));
}

void fragment() {
	vec2 uv = (v_wp.xz - org) / size_m;
	ivec2 tsz = textureSize(cls_l, 0);
	ivec2 tc = clamp(ivec2(floor(uv * vec2(tsz))), ivec2(0), tsz - 1);
	int cls = int(texelFetch(cls_l, tc, 0).r * 255.0 + 0.5);
	vec2 p = v_wp.xz;
	float px = max(max(fwidth(p.x), fwidth(p.y)), 0.004);
	float slope = 1.0 - clamp(normalize(v_n).y, 0.0, 1.0);
	vec3 col;
	vec3 emit = vec3(0.0);
	float wet = 0.0;
	float calm = 0.0;                      // 1 = Boss 场里：地面要素净（水洼、倒影收着），别跟招式的预警圈抢
	float n_big = fbm(p * 0.42);           // 约 70 米一大团
	float n_mid = fbm(p * 1.9 + 3.7);
	float n_fine = fbm(p * 11.0 + 1.3);

	if (core) {
		vec4 g = texture(cls_l, uv);
		float rd = (g.g * 255.0 - 128.0) / 127.0 * 8.0;       // 离路边几米（路里为正）
		float pz = (g.b * 255.0 - 128.0) / 127.0 * 8.0;
		float car = smoothstep(0.4, 0.6, g.a);
		float near_k = clamp(1.5 - px * 14.0, 0.0, 1.0);      // 近看才有的碎细节

		// ---- 人行道 / 空地：0.6×0.3 的错缝砖 + 3 米一道分格缝，每块砖明暗差一点
		vec2 bp = p;
		float row = floor(bp.y / 0.3);
		bp.x += mod(row, 2.0) * 0.3;
		vec3 walk = vec3(0.47, 0.44, 0.56);
		walk *= 1.0 + (h2(bp / vec2(0.6, 0.3)) - 0.5) * 0.16 * near_k;
		walk *= 1.0 + (h2(p / 3.0) - 0.5) * 0.07;
		walk *= 0.97 + 0.05 * step(0.55, n_mid);
		walk *= 1.0 - 0.18 * joints(bp, vec2(0.6, 0.3), 0.008, px);
		walk *= 1.0 - 0.22 * joints(p, vec2(3.0), 0.025, px);

		// ---- 石板广场（原来的草地）：2.4 米大板，斜着拼两种灰，隔四块一道深色嵌条
		vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p;
		vec2 cq = floor(q / 2.4);
		float chk = mod(cq.x + cq.y, 2.0);
		vec3 slab = mix(vec3(0.40, 0.37, 0.51), vec3(0.45, 0.42, 0.55), chk);
		slab *= 1.0 + (h2(q / 2.4) - 0.5) * 0.12;
		slab *= 0.96 + 0.06 * step(0.5, n_mid);
		slab *= 1.0 - 0.28 * joints(q, vec2(2.4), 0.02, px);
		slab *= 1.0 - 0.10 * joints(q + 0.6, vec2(1.2), 0.008, px) * step(0.72, h2(q / 2.4 + 91.0));
		float inl = joints(q, vec2(19.2), 0.16, px);
		slab = mix(slab, vec3(0.26, 0.24, 0.37), inl);
		// 广场收边：一圈深色石条 + 一道浅线
		slab = mix(slab, vec3(0.27, 0.25, 0.38), band(0.0, 0.9, pz, px));
		slab = mix(slab, vec3(0.60, 0.57, 0.70), band(0.9, 1.05, pz, px));

		col = mix(walk, slab, aastep(0.0, pz, px));
		if (cls == 4) col = vec3(0.34, 0.30, 0.36);
		else if (cls == 8) col = vec3(0.62, 0.56, 0.52);

		// ---- 沥青：细骨料、补过的块、裂缝、井盖、路边石和白边线
		vec3 asph = vec3(0.235, 0.222, 0.335) * (0.96 + 0.07 * step(0.52, n_big));
		asph *= 1.0 + (n_fine - 0.5) * 0.55 * near_k;
		vec2 pc = p / vec2(7.0, 4.5);
		float patch = step(0.86, h2(pc)) * band(0.12, 0.88, fract(pc.x), px / 7.0) * band(0.15, 0.85, fract(pc.y), px / 4.5);
		asph *= 1.0 - 0.16 * patch;
		float crack = (1.0 - smoothstep(0.006, 0.016, abs(fbm(p * 1.3 + 9.0) - 0.5))) * step(0.55, n_big) * near_k;
		asph *= 1.0 - 0.38 * crack;
		vec2 mc = floor(p / 21.0);
		vec2 mo = (mc + 0.25 + 0.5 * vec2(h2(mc + 5.0), h2(mc + 17.0))) * 21.0;
		float mr = length(p - mo);
		float man = step(0.45, h2(mc + 31.0)) * car;
		vec3 mcol = vec3(0.30, 0.28, 0.38) * (0.8 + 0.3 * step(0.5, fract(mr * 9.0)));
		asph = mix(asph, mcol, man * (1.0 - aastep(0.42, mr, px)));
		asph = mix(asph, vec3(0.12, 0.11, 0.18), man * band(0.42, 0.47, mr, px));
		// 园路（不走车的）：浅一点的小方石铺的，不是沥青
		vec3 path = vec3(0.33, 0.31, 0.43) * (1.0 + (h2(p / 0.9) - 0.5) * 0.14 * near_k) * (1.0 - 0.22 * joints(p, vec2(0.9), 0.015, px));
		asph = mix(path, asph, car);
		// 靠边的水沟、白边线；中线（漆磨花了一点）
		vec3 road = mix(asph, vec3(0.36, 0.34, 0.44), band(0.0, 0.38, rd, px) * car);
		float worn = 0.72 + 0.28 * step(0.34, fbm(p * 7.0));
		vec3 white = vec3(0.80, 0.78, 0.88);
		road = mix(road, white * worn, band(0.75, 0.90, rd, px) * car);
		float pt = (texture(paint_tex, uv).r * 255.0 - 128.0) / 127.0;
		road = mix(road, white * worn, aastep(0.0, pt, px));
		float on_road = aastep(0.0, rd, px);
		if (cls != 1) {
			// 路缘石 + 盲道（黄条，路缘往里 1.2 米，凸点）
			float curb = band(-0.28, 0.0, rd, px) * mix(0.22, 1.0, car);
			col = mix(col, vec3(0.64, 0.61, 0.72), curb);
			col = mix(col, col * 0.55, band(-0.34, -0.28, rd, px) * car);
			float tac = band(-1.75, -1.35, rd, px) * smoothstep(0.5, 0.8, g.a) * step(pz, 0.2);
			vec2 dt = fract(p / 0.1) - 0.5;
			col = mix(col, vec3(0.64, 0.53, 0.30) * (1.0 - 0.18 * step(0.30, length(dt)) * near_k), tac);
			col = mix(col, road, on_road);
			wet = on_road * mix(0.55, 1.0, car);
		}
		if (cls == 1) {
			// 水面：品红的天光反射 + 一条条硬边的碎光
			float rip = fbm(p * vec2(0.9, 2.6) + vec2(TIME * 0.35, 3.0));
			col = mix(vec3(0.13, 0.15, 0.34), vec3(0.62, 0.30, 0.62), 0.35);
			emit += vec3(1.0, 0.55, 0.80) * step(0.62, rip) * 0.25;
			wet = 0.6;
		}

		// ---- 中央擂台：同心石环 + 嵌在地里的光带（慢慢呼吸），正对铁塔
		vec2 ap = p - arena.xy;
		float ar = length(ap);
		if (ar < arena.z + 1.5) {
			float an = atan(ap.y, ap.x) / TAU;
			float inside = 1.0 - aastep(arena.z, ar, px);
			float ring_i = floor(ar / 4.0);
			float segs = max(ring_i * 6.0, 6.0);
			float a1 = fract(an * segs + ring_i * 0.5);
			vec3 st = mix(vec3(0.28, 0.25, 0.38), vec3(0.33, 0.30, 0.44), step(0.5, h2(vec2(ring_i, floor(an * segs + ring_i * 0.5) + 60.0))));
			float arc = ar * TAU / segs;                 // 一块的弧长
			st *= 1.0 - 0.35 * (1.0 - smoothstep(0.02, 0.02 + px, min(a1, 1.0 - a1) * arc));
			st *= 1.0 - 0.35 * (1.0 - smoothstep(0.02, 0.02 + px, abs(fract(ar / 4.0 + 0.5) - 0.5) * 4.0));
			st *= 0.96 + 0.06 * step(0.5, n_mid);
			col = mix(col, st, inside);
			wet = mix(wet, 0.8, inside);
			float pulse = 0.75 + 0.25 * sin(TIME * 1.6 - ar * 0.18);
			vec3 pk = vec3(1.0, 0.28, 0.60);
			vec3 cy = vec3(0.30, 0.88, 1.0);
			float l1 = band(40.6, 41.0, ar, px);
			float l2 = band(19.8, 20.2, ar, px);
			float sp = fract(an * 24.0 + TIME * 0.06);
			float l3 = band(37.4, 38.6, ar, px) * step(0.30, sp) * step(sp, 0.55);
			float sp2 = fract(an * 12.0 - TIME * 0.05);
			float l4 = band(21.4, 22.6, ar, px) * step(0.36, sp2) * step(sp2, 0.5);
			float l5 = band(6.0, 6.3, ar, px);
			float gl5 = clamp(1.0 - abs(ar - 40.8) / 2.4, 0.0, 1.0) * 0.16 + clamp(1.0 - abs(ar - 20.0) / 1.8, 0.0, 1.0) * 0.14;
			emit += (pk * l1 + cy * l2 * 0.9 + pk * l3 * 0.8 + cy * l4 * 0.8 + vec3(1.0, 0.85, 0.95) * l5 * 0.8) * pulse;
			emit += mix(cy, pk, step(30.0, ar)) * gl5 * pulse * inside;
			col = mix(col, vec3(0.9), clamp(l1 + l2 + l3 + l4 + l5, 0.0, 1.0) * 0.5);
		}

		// ---- 铁塔 Boss 场：塔脚之间一块顺着塔身的深色大石板（正中一座八角阵），外面一圈圈弧形石条；光带慢慢呼吸、往塔心流
		vec2 tp = p - boss.xy;
		float tr = length(tp);
		if (tr < boss.z + 1.5) {
			float tin = 1.0 - aastep(boss.z, tr, px);
			float tca = cos(boss.w);
			float tsa = sin(boss.w);
			vec2 tq = vec2(tp.x * tca + tp.y * tsa, -tp.x * tsa + tp.y * tca);     // 铁塔自己的坐标（塔脚在 ±44, ±44）
			vec2 ta = abs(tq);
			float sq = max(ta.x, ta.y);
			float oct = (ta.x + ta.y) * 0.7071;
			float di = abs(ta.x - ta.y) * 0.7071;                                   // 离对角线几米
			float tan_ = atan(tp.y, tp.x) / TAU;
			// 外面：6 米一圈的弧形石条
			float ri = floor(tr / 6.0);
			float sg = max(ri * 6.0, 6.0);
			float ta1 = fract(tan_ * sg + ri * 0.5);
			vec3 so = mix(vec3(0.35, 0.32, 0.46), vec3(0.40, 0.37, 0.52), step(0.5, h2(vec2(ri + 200.0, floor(tan_ * sg + ri * 0.5) + 90.0))));
			so *= 1.0 - 0.32 * (1.0 - smoothstep(0.025, 0.025 + px, min(ta1, 1.0 - ta1) * tr * TAU / sg));
			so *= 1.0 - 0.32 * (1.0 - smoothstep(0.025, 0.025 + px, abs(fract(tr / 6.0 + 0.5) - 0.5) * 6.0));
			// 塔脚之间：3 米方石板，深一档
			vec3 si = vec3(0.315, 0.28, 0.41) * (1.0 + (h2(tq / 3.0 + 40.0) - 0.5) * 0.16);
			si *= 1.0 - 0.34 * joints(tq, vec2(3.0), 0.02, px);
			si *= 1.0 - 0.14 * joints(tq + 0.75, vec2(1.5), 0.008, px) * step(0.8, h2(tq / 3.0 + 7.0));
			vec3 tst = mix(so, si, 1.0 - aastep(36.0, sq, px));
			tst = mix(tst, vec3(0.16, 0.14, 0.23), band(35.0, 36.6, sq, px));
			tst *= 0.96 + 0.06 * step(0.5, n_mid);
			col = mix(col, tst, tin);
			wet = mix(wet, 0.40, tin);
			calm = tin;
			vec3 rd_c = vec3(1.0, 0.20, 0.26);
			vec3 am_c = vec3(1.0, 0.56, 0.20);
			vec3 pl_c = vec3(1.0, 0.86, 0.84);
			float tpl = 0.72 + 0.28 * sin(TIME * 1.4 - tr * 0.12);
			float b1 = band(84.0, 84.6, tr, px);
			float q1 = fract(tan_ * 48.0 + TIME * 0.05);
			float b2 = band(81.0, 82.4, tr, px) * step(0.30, q1) * step(q1, 0.58);
			float b3 = band(59.8, 60.1, tr, px);
			float b4 = band(35.65, 35.95, sq, px);
			float b5 = band(22.0, 22.45, tr, px);
			float q2 = fract(tan_ * 24.0 - TIME * 0.06);
			float b6 = band(24.2, 25.2, tr, px) * step(0.34, q2) * step(q2, 0.54);
			float in22 = 1.0 - step(22.0, tr);
			float b7 = max(band(15.35, 15.6, sq, px), band(15.35, 15.6, oct, px)) * in22;
			float b8 = band(8.0, 8.35, tr, px);
			// 对角线：从四条塔脚往塔心流的光
			float run2 = fract(tr / 7.0 + TIME * 0.55);
			float b9 = (1.0 - aastep(0.17, di, px)) * step(25.8, tr) * step(tr, 50.0) * step(0.12, run2) * step(run2, 0.62);
			float gw = clamp(1.0 - abs(tr - 84.3) / 3.0, 0.0, 1.0) * 0.16 + clamp(1.0 - abs(tr - 22.2) / 2.2, 0.0, 1.0) * 0.14
					+ clamp(1.0 - abs(sq - 35.8) / 1.8, 0.0, 1.0) * 0.10 * step(tr, 70.0);
			emit += (rd_c * (b1 + b2 * 0.8 + b5 + b9 * 0.9) + am_c * (b3 * 0.7 + b4 * 0.9 + b6 * 0.85) + pl_c * (b7 * 0.75 + b8 * 0.85)) * tpl * 0.62;
			emit += rd_c * gw * tpl * tin * 0.7;
			col = mix(col, vec3(0.9), clamp(b1 + b2 + b3 + b4 + b5 + b6 + b7 + b8 + b9, 0.0, 1.0) * 0.4);
		}

		// ---- 大街两边嵌在地里的光带：一段段往铁塔那头流
		float al = dot(ap, tower_dir);
		float lat = abs(dot(ap, vec2(-tower_dir.y, tower_dir.x)));
		if (al > arena.z && al < 196.0 && lat < 16.0 && rd > 0.6) {
			float run = fract(al / 9.0 - TIME * 0.55);
			float seg = step(0.10, run) * step(run, 0.62);
			float hl = band(12.35, 12.60, lat, px) * seg;
			float ha = clamp(1.0 - abs(lat - 12.48) / 1.5, 0.0, 1.0) * seg * 0.20;
			emit += vec3(1.0, 0.30, 0.58) * (hl * (0.7 + 0.35 * run) + ha);
		}

		// ---- 地面光：光斑做成三档（赛璐璐的硬边光圈），不是软糊糊的一片
		vec3 gl = texture(glow_tex, uv).rgb;
		float li = max(gl.r, max(gl.g, gl.b));
		float bd = smoothstep(0.10, 0.13, li) * 0.36 + smoothstep(0.30, 0.33, li) * 0.22 + smoothstep(0.62, 0.66, li) * 0.14;
		vec3 hue = gl / max(li, 0.001);
		emit += hue * bd * (0.24 + col * 0.60) * glow_k;

		// ---- 雨后：沥青上的霓虹倒影 + 水洼
		vec3 vw = v_wp - CAMERA_POSITION_WORLD;
		float vl = length(vw);
		vec2 vd = normalize(vw.xz + vec2(1e-4));
		float graze = 1.0 - clamp(-vw.y / max(vl, 0.01), 0.0, 1.0);      // 越平看越亮
		float fres = graze * graze * graze;
		float pud = smoothstep(0.645, 0.66, fbm(p * 0.95 + 21.0)) * (1.0 - smoothstep(0.02, 0.06, slope)) * (1.0 - calm);
		float w = wet * mix(0.62, 1.15, pud) * fres * wet_k * clamp(1.4 - vl / 260.0, 0.0, 1.0);
		if (w > 0.01) {
			vec2 jig = (vec2(n_fine, n_mid) - 0.5) * mix(2.2, 0.5, pud);
			vec3 r = texture(glow_tex, uv + (vd * 4.0 + jig) / size_m).rgb * 0.45;
			r += texture(glow_tex, uv + (vd * 9.0 + jig * 1.5) / size_m).rgb * 0.40;
			r += texture(glow_tex, uv + (vd * 16.0 + jig * 2.0) / size_m).rgb * 0.36;
			r += texture(glow_tex, uv + (vd * 26.0 + jig * 2.4) / size_m).rgb * 0.30;
			float rl = max(r.r, max(r.g, r.b));
			// 颜色提纯（几下采样平均完会发灰发浑），竖着拉出一道道亮纹
			r = max(mix(vec3(dot(r, vec3(0.33))), r, 1.75), vec3(0.0));
			float streak = 0.82 + 0.18 * step(0.5, fbm(vec2(dot(p, vec2(-vd.y, vd.x)) * 2.2, dot(p, vd) * 0.30)));
			r *= smoothstep(0.05, 0.11, rl) * (0.50 + 0.30 * smoothstep(0.22, 0.26, rl) + 0.25 * smoothstep(0.48, 0.52, rl)) * streak;
			emit += r * w * 0.9;
			// 水洼映天：粉紫，边上一圈细亮线
			col = mix(col, vec3(0.36, 0.22, 0.46), pud * wet * fres * 0.5);
		}
	} else {
		// 外圈：城区底 + 东京湾
		if (cls == 1) {
			col = vec3(0.12, 0.135, 0.31);
		} else {
			vec2 bk = abs(fract(p / vec2(64.0, 64.0)) - 0.5);
			float grid = step(0.42, max(bk.x, bk.y));
			col = mix(vec3(0.34, 0.31, 0.44), vec3(0.21, 0.20, 0.31), grid);
			emit += vec3(1.0, 0.72, 0.45) * grid * 0.10;
		}
	}
	// 陡坡（坎、坡道边）：灰岩
	float rk = smoothstep(0.42, 0.48, slope);
	col = mix(col, vec3(0.40, 0.37, 0.46) * (0.92 + 0.12 * step(0.5, fbm(vec2(p.x + p.y, v_wp.y * 3.0)))), rk * (cls == 3 ? 0.0 : 1.0));
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
