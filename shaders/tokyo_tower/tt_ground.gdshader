shader_type spatial;
// TT-01 东京铁塔一带的地面（晴夜，SCN-12 起干爽干净：不倒影、不打补丁）：按烘好的地类图上色，走游戏的两段式三渲二光照（cel_light），夜里的光靠两样：
// · 环境光 = 暗部的紫（tt_level 的 _cel_env），月光从左上来
// · 烘好的「地面光」贴图 glow（路灯光斑、店面 / 霓虹溢光、铁塔脚下的橙光）：当自发光加，颜色乘一点地面固有色
// 核心 1 米 RGBA：R 地类（0 空地 1 水 3 道路 4 铁路 5 桥 6 建筑 8 沙滩；12-11 草地清空，2 / 7 没有了）、
//   G 到路边的距离（128 = 路边、路里更大、±4 米；和 paint_tex 一起由 _tasks/worlds/tools/road_edge.py 算）、B 石板广场的距离场、A 车行路范围（园路没有路缘 / 边线）
// paint_tex 0.5 米一格：路面标线的距离场（±1 米）。线、路缘都从距离场算，近看是锐利的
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
uniform vec3 arena = vec3(-215.0, 235.0, 44.0);      // 中央擂台：x、z、半径
uniform vec4 boss = vec4(81.0, -1.4, 88.0, -0.97);      // 铁塔 Boss 场：x、z、半径、铁塔的朝向（弧度）
uniform vec2 tower_dir = vec2(0.78, -0.62);          // 擂台 → 铁塔（正对铁塔的大街）
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying vec3 v_n;

void vertex() {
	// 内外圈网格都已烘成世界坐标，分块及合批不再平移。省去逐顶点重复变换，投影仍由引擎处理。
	// 若以后改用格内坐标或移动地表，须恢复模型变换。pf113c_verify 会检查两条建场路径的全局变换。
	v_wp = VERTEX;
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

// 标线图的三次 B 样条取样：线性过滤取四下。road_edge.py 的 dash() 就是照这个取法解的每格的值，两边要一起改
float smooth_tap(vec2 uv) {
	vec2 n = size_m * 2.0;
	vec2 q = uv * n - 0.5;
	vec2 i = floor(q);
	vec2 a = q - i;
	vec2 b = 1.0 - a;
	vec2 w1 = (4.0 + a * a * (3.0 * a - 6.0)) / 6.0;
	vec2 w3 = a * a * a / 6.0;
	vec2 g0 = b * b * b / 6.0 + w1;
	vec2 g1 = 1.0 - g0;
	vec2 p0 = (i - 0.5 + w1 / g0) / n;
	vec2 p1 = (i + 1.5 + w3 / g1) / n;
	return g0.y * (g0.x * textureLod(paint_tex, p0, 0.0).r + g1.x * textureLod(paint_tex, vec2(p1.x, p0.y), 0.0).r)
			+ g1.y * (g0.x * textureLod(paint_tex, vec2(p0.x, p1.y), 0.0).r + g1.x * textureLod(paint_tex, p1, 0.0).r);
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

	if (core) {
		// G 是照路的中心线算好的准确距离，线性取一次就是一条直线
		vec4 g = texture(cls_l, uv);
		float car = smoothstep(0.4, 0.6, g.a);
		float rd = (g.g * 255.0 - 128.0) / 127.0 * 4.0;       // 离路边几米（路里为正）
		float pz = (g.b * 255.0 - 128.0) / 127.0 * 8.0 + 1.6;      // 广场往外放 1.6 米：旧园路在图上占的窄槽填平，路盖在上面
		float near_k = clamp(1.5 - px * 14.0, 0.0, 1.0);      // 近看才有的碎细节

		// ---- 人行道 / 空地：0.6×0.3 的错缝砖 + 3 米一道分格缝，每块砖明暗只差一丝
		vec2 bp = p;
		float row = floor(bp.y / 0.3);
		bp.x += mod(row, 2.0) * 0.3;
		vec3 walk = vec3(0.53, 0.52, 0.67);
		walk *= 1.0 + (h2(bp / vec2(0.6, 0.3)) - 0.5) * 0.04 * near_k;
		walk *= 1.0 + (h2(p / 3.0) - 0.5) * 0.03;
		walk *= 1.0 - 0.10 * joints(bp, vec2(0.6, 0.3), 0.008, px);
		walk *= 1.0 - 0.16 * joints(p, vec2(3.0), 0.025, px);

		// ---- 石板广场（原来的草地）：2.4 米大板，斜着拼两种灰，隔四块一道深色嵌条
		vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p;
		vec2 cq = floor(q / 2.4);
		float chk = mod(cq.x + cq.y, 2.0);
		vec3 slab = mix(vec3(0.46, 0.45, 0.60), vec3(0.50, 0.49, 0.64), chk);
		slab *= 1.0 + (h2(q / 2.4) - 0.5) * 0.03;
		slab *= 1.0 - 0.16 * joints(q, vec2(2.4), 0.02, px);
		float inl = joints(q, vec2(19.2), 0.16, px);
		slab = mix(slab, vec3(0.36, 0.35, 0.50), inl);

		col = mix(walk, slab, aastep(0.0, pz, px));
		if (cls == 4) col = vec3(0.34, 0.30, 0.36);
		else if (cls == 8) col = vec3(0.62, 0.56, 0.52);
		else if (cls == 1) {
			// 水面：品红的天光反射 + 一条条硬边的碎光（先画，路和路缘盖在上面，岸线就是路缘那条顺的线）
			float rip = fbm(p * vec2(0.9, 2.6) + vec2(TIME * 0.35, 3.0));
			col = mix(vec3(0.13, 0.15, 0.34), vec3(0.62, 0.30, 0.62), 0.35);
			emit += vec3(1.0, 0.55, 0.80) * step(0.62, rip) * step(rd, -0.34) * 0.14;
		}

		// 路面混色权重为零的像素不需要求井盖与园路砖缝。保留所有隐式导数采样，
		// 路缘在车道外仍可见，继续沿用原覆盖率，不能跟着省略。
		float on_road = aastep(0.0, rd, px);
		vec3 road = vec3(0.0);
		if (on_road > 0.0) {
			// ---- 沥青：平涂一色 + 井盖、路边石和白边线（SCN-12：骨料噪点、补丁、裂缝都去掉）
			vec3 asph = vec3(0.30, 0.30, 0.43);
			vec2 mc = floor(p / 21.0);
			vec2 mo = (mc + 0.25 + 0.5 * vec2(h2(mc + 5.0), h2(mc + 17.0))) * 21.0;
			float mr = length(p - mo);
			float man = step(0.70, h2(mc + 31.0)) * car;
			vec3 mcol = vec3(0.35, 0.34, 0.47) * (0.94 + 0.10 * step(0.5, fract(mr * 9.0)));
			// 井盖和外沿共用同一道抗锯齿边界，只求一次，仍按原顺序混色。
			float rim = aastep(0.42, mr, px);
			asph = mix(asph, mcol, man * (1.0 - rim));
			asph = mix(asph, vec3(0.23, 0.22, 0.34), man * (rim * (1.0 - aastep(0.47, mr, px))));
			// 园路（不走车的）：浅一点的小方石铺的，不是沥青
			vec3 path = vec3(0.42, 0.41, 0.55) * (1.0 + (h2(p / 0.9) - 0.5) * 0.04 * near_k) * (1.0 - 0.14 * joints(p, vec2(0.9), 0.015, px));
			asph = mix(path, asph, car);
			// 靠边的水沟、白边线、中线
			// 水沟、路缘与沥青的零米边界完全重合，共用原来的道路覆盖率。
			road = mix(asph, vec3(0.40, 0.40, 0.53), on_road * (1.0 - aastep(0.38, rd, px)) * car);
			vec3 white = vec3(0.86, 0.86, 0.94);
			road = mix(road, white, band(0.75, 0.90, rd, px) * car);
			// 车道线：0.4 米宽，贴图 0.5 米一格，每格的值是按 smooth_tap 的取样解出来的，边才是直的（贴图没有 mipmap，分支里直接取第 0 层）。
			// 距离场只存到 ±1 米：远处的像素宽度要封顶，不然整条路都蒙一层白，封顶以后按比例淡掉
			float line = (smooth_tap(uv) * 255.0 - 128.0) / 127.0;
			float lpx = min(px, 1.2);
			road = mix(road, white, aastep(0.0, line, lpx) * lpx / px);
		}
		// 路缘石（SCN-12：沿路缘那道黄盲道去掉，它和路缘并排像两条波浪线）
		float edge = aastep(-0.28, rd, px);
		float curb = edge * (1.0 - on_road) * mix(0.22, 1.0, car);
		col = mix(col, vec3(0.74, 0.73, 0.85), curb);
		col = mix(col, col * 0.78, aastep(-0.34, rd, px) * (1.0 - edge) * car);
		col = mix(col, road, on_road);

		// ---- 中央擂台：同心石环 + 嵌在地里的光带（慢慢呼吸），正对铁塔
		vec2 ap = p - arena.xy;
		float ar = length(ap);
		if (ar < arena.z + 1.5) {
			float an = atan(ap.y, ap.x) / TAU;
			float inside = 1.0 - aastep(arena.z, ar, px);
			float ring_i = floor(ar / 4.0);
			float segs = max(ring_i * 6.0, 6.0);
			float a1 = fract(an * segs + ring_i * 0.5);
			vec3 st = mix(vec3(0.36, 0.35, 0.50), vec3(0.40, 0.39, 0.54), step(0.5, h2(vec2(ring_i, floor(an * segs + ring_i * 0.5) + 60.0))));
			float arc = ar * TAU / segs;                 // 一块的弧长
			st *= 1.0 - 0.22 * (1.0 - smoothstep(0.02, 0.02 + px, min(a1, 1.0 - a1) * arc));
			st *= 1.0 - 0.22 * (1.0 - smoothstep(0.02, 0.02 + px, abs(fract(ar / 4.0 + 0.5) - 0.5) * 4.0));
			col = mix(col, st, inside);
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

		// ---- 铁塔 Boss 场：塔脚之间一块顺着塔身的深一档大石板（正中一座八角阵；地面素净，不跟招式的预警圈抢），外面一圈圈弧形石条；光带慢慢呼吸、往塔心流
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
			vec3 so = mix(vec3(0.40, 0.39, 0.54), vec3(0.43, 0.42, 0.57), step(0.5, h2(vec2(ri + 200.0, floor(tan_ * sg + ri * 0.5) + 90.0))));
			so *= 1.0 - 0.20 * (1.0 - smoothstep(0.025, 0.025 + px, min(ta1, 1.0 - ta1) * tr * TAU / sg));
			so *= 1.0 - 0.20 * (1.0 - smoothstep(0.025, 0.025 + px, abs(fract(tr / 6.0 + 0.5) - 0.5) * 6.0));
			// 塔脚之间：3 米方石板，深一档
			vec3 si = vec3(0.35, 0.34, 0.48) * (1.0 + (h2(tq / 3.0 + 40.0) - 0.5) * 0.04);
			si *= 1.0 - 0.22 * joints(tq, vec2(3.0), 0.02, px);
			vec3 tst = mix(so, si, 1.0 - aastep(36.0, sq, px));
			tst = mix(tst, vec3(0.24, 0.23, 0.36), band(35.0, 36.6, sq, px));
			col = mix(col, tst, tin);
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
		if (al > arena.z && al < 196.0 && lat < 16.0 && rd > 0.2) {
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
		emit += hue * bd * (0.24 + col * 0.46) * glow_k;       // 地面提亮了，乘色那份跟着收，光斑亮度不变
	} else {
		// 外圈：城区底 + 东京湾
		if (cls == 1) {
			col = vec3(0.12, 0.15, 0.37);
		} else {
			vec2 bk = abs(fract(p / vec2(64.0, 64.0)) - 0.5);
			float grid = step(0.42, max(bk.x, bk.y));
			col = mix(vec3(0.40, 0.39, 0.54), vec3(0.28, 0.28, 0.41), grid);
			emit += vec3(1.0, 0.72, 0.45) * grid * 0.10;
		}
	}
	// 陡坡（坎、坡道边）：一色的石墙
	float rk = smoothstep(0.42, 0.48, slope);
	col = mix(col, vec3(0.48, 0.47, 0.61), rk * (cls == 3 ? 0.0 : 1.0));
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
