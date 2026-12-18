// NovaComic 飞矛的锥形气浪（nvc.gd lance / wind）：一张绕飞行轴朝镜头的长面片，节点原点 = 矛尖、−Z = 飞行方向。
// 画的是「弹头形的一笔」：尖头 + 参差的笔触尾巴；里面从上到下 = 青白描边 / 品红流线 / 墨与深蓝的暗带 / 中轴墨线 / 白与青的笔触填充；
// 锥身外面还有几道脱开的笔触；中轴下面一根墨发丝上串着几颗墨星（品红光晕）和一条折线细电。
// grow 0 → 1 从矛尖往后长出来；dis 0 → 1 按方格消融（先变墨方块再没）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float len = 14.0;       // 米
uniform float rad = 1.6;        // 锥身半宽（米）
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float grow = 1.0;
uniform float dis = 0.0;
uniform float white = 0.0;      // 白的多少（档位越高越白）
uniform float inks = 1.0;       // 1 = 画墨星 / 墨线 / 细电；0 = 只有笔触（气浪）
uniform float opac = 1.0;
uniform float hollow = 0.0;     // 1 = 锥身里不铺底色，只留笔触（气浪）
const float PAD = 2.1;          // 面片半高 = rad × PAD

void vertex() {
	vec3 tip = MODEL_MATRIX[3].xyz;
	vec3 dir = -normalize(MODEL_MATRIX[2].xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 mid = tip - dir * len * 0.5;
	vec3 side = cross(dir, cam - mid);
	float sl = length(side);
	side = sl > 0.0001 ? side / sl : vec3(0.0, 1.0, 0.0);
	if (side.y < 0.0) {
		side = -side;
	}
	vec3 wp = tip + dir * rad * 0.25 - dir * len * (1.0 - UV.x) + side * (1.0 - 2.0 * UV.y) * rad * PAD;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float x = UV.x;                              // 0 尾 → 1 尖
	float y = (1.0 - 2.0 * UV.y) * PAD;          // 锥身半宽 = 1，正 = 上
	float tk = nc_tick(t);
	float asp = len / rad;
	// ---- 外形
	float xn = 0.58;
	float nose = clamp((x - xn) / (1.0 - xn), 0.0, 1.0);
	float w = pow(max(1.0 - pow(nose, 1.45), 0.0), 0.82) * mix(0.66, 1.0, smoothstep(0.0, xn, x));
	float q = y / max(w, 0.001);
	float aq = abs(q);
	// ---- 条纹（沿 x 拉长、往后流）
	vec2 su = vec2(x * asp * 0.04 + t * 2.2 + seed, y * 0.3 + seed * 3.1);
	float s1 = texture(nz_b, su).r;
	float s2 = texture(nz_b, su * vec2(1.6, 2.4) + vec2(tk * 0.9, 0.37)).r;
	float s3 = texture(nz_a, vec2(x * asp * 0.018 + t * 1.2, y * 0.8 + seed)).b;
	// ---- 尾巴：每一行有自己的长度
	float row = texture(nz_a, vec2(0.13 + seed + tk * 0.21, y * 0.9)).b * 0.5 + texture(nz_b, vec2(0.61 + seed, y * 3.1 + tk * 0.4)).r * 0.3 + nc_hash(floor(y * 23.0) + seed + tk * 5.0) * 0.2;
	float tail = (1.0 - grow) + grow * (0.01 + row * 0.5 * (0.3 + 0.7 * smoothstep(0.0, 0.9, aq)));
	float alive = nc_cut(x, tail, 0.004);
	float inside = (1.0 - nc_cut(aq, 1.0, 0.012)) * alive;
	// ---- 锥身里面：平涂
	vec3 col = c_body.rgb;
	float fill = s1 * 0.62 + s2 * 0.38 - q * 0.16 + white * 0.14 + nose * 0.10;
	col = mix(col, c_light.rgb, nc_cut(fill, 0.44, 0.012));
	col = mix(col, c_white.rgb, nc_cut(fill, 0.56, 0.012));
	// 上半的暗带：深蓝里夹墨
	float dk = nc_cut(q, 0.20 + (s3 - 0.5) * 0.22, 0.012) * (1.0 - nc_cut(q, 0.74 + (s2 - 0.5) * 0.2, 0.012));
	dk *= 1.0 - nc_cut(nose, 0.55, 0.05);
	col = mix(col, c_deep.rgb, dk);
	col = mix(col, c_ink.rgb, dk * nc_cut(s1 * 0.7 + s3 * 0.5 - (q - 0.45) * 0.4, 0.52, 0.015));
	// 中轴墨线（越往尖越细）
	float core = 1.0 - nc_cut(abs(q - 0.06), (0.075 + 0.05 * s3) * (1.0 - nose * 0.7), 0.01);
	col = mix(col, c_ink.rgb, core * inks);
	// 品红流线：上缘里面一道、暗带下沿一道（断断续续）
	float mg = (1.0 - nc_cut(abs(q - 0.82), 0.045, 0.01)) * nc_cut(s2, 0.42, 0.02);
	mg = max(mg, (1.0 - nc_cut(abs(q - 0.17), 0.028, 0.008)) * nc_cut(s1, 0.46, 0.02));
	mg = max(mg, (1.0 - nc_cut(abs(q + 0.62), 0.022, 0.008)) * nc_cut(s3, 0.55, 0.02));
	col = mix(col, c_acc.rgb, mg * inks);
	// 描边：青，条纹亮的地方白
	float rim = nc_cut(aq, 0.90, 0.012);
	col = mix(col, c_light.rgb, rim);
	col = mix(col, c_white.rgb, rim * nc_cut(s1 + nose * 0.5, 0.5, 0.02));
	float a = inside * mix(1.0, nc_cut(fill, 0.47, 0.012), hollow);
	// ---- 锥身外面：脱开的笔触
	float od = aq - 1.0;
	float so = texture(nz_b, vec2(x * asp * 0.028 + t * 1.5 + seed * 2.0, y * 0.42 + 0.7)).r;
	float so2 = texture(nz_a, vec2(x * asp * 0.012 + t * 0.6, y * 0.6 + seed)).g;
	float stroke = nc_cut(so - od * 0.5 - nose * 0.55, 0.50, 0.012) * step(0.0, od) * alive * (1.0 - inside);
	vec3 scol = mix(c_light.rgb, c_white.rgb, nc_cut(so, 0.60, 0.015));
	scol = mix(scol, c_acc.rgb, nc_cut(so2, 0.66, 0.02) * inks);
	scol = mix(scol, c_body.rgb, nc_cut(od, 0.5, 0.04));
	col = mix(col, scol, stroke);
	a = max(a, stroke);
	// ---- 墨发丝 + 墨星 + 折线细电
	vec3 add = vec3(0.0);
	if (inks > 0.5) {
		float hy = y + 0.26;
		float hair = (1.0 - nc_cut(abs(hy), 0.012, 0.005)) * nc_cut(x, 0.16, 0.02) * (1.0 - nc_cut(x, 0.86, 0.02));
		float star = 0.0;
		float halo = 0.0;
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float xi = 0.30 + 0.21 * fi + (nc_hash(fi + seed) - 0.5) * 0.08;
			float sz = (0.11 + 0.10 * nc_hash(fi * 3.1 + seed)) * (0.8 + 0.4 * nc_hash(fi + floor(t * fps * 0.5)));
			vec2 sp = vec2((x - xi) * asp, hy);
			float sv = nc_star4(sp, vec2(sz * 3.4, sz));
			star = max(star, 1.0 - nc_cut(sv, 1.0, 0.04));
			halo = max(halo, exp(-max(sv - 1.0, 0.0) * 2.6));
		}
		float inkm = max(hair, star) * alive;
		add += c_acc.rgb * halo * 0.9 * (1.0 - inkm) * alive;
		col = mix(col, c_white.rgb, clamp(halo * 1.4 - 0.75, 0.0, 1.0) * (1.0 - inkm));
		col = mix(col, c_ink.rgb, inkm);
		a = max(a, inkm);
		// 折线细电：白芯品红边，一段有一段没有
		float zx = x * asp * 0.55 + seed * 7.0;
		float zs = floor(t * fps * 0.5);
		float zy = -0.5 + (nc_zig(zx, zs) - 0.5) * 0.42;
		float seg = step(nc_hash(floor(zx * 0.22) + zs * 1.7), 0.55);
		float zd = abs(y - zy);
		float zl = (1.0 - nc_cut(zd, 0.016, 0.006)) * seg * alive * step(x, 0.9);
		float ze = (1.0 - nc_cut(zd, 0.045, 0.01)) * seg * alive * step(x, 0.9);
		col = mix(col, c_acc.rgb, ze);
		col = mix(col, c_white.rgb, zl);
		a = max(a, ze);
	}
	// ---- 方格消融
	if (dis > 0.001) {
		vec2 cg = vec2(x * len, y * rad) / 0.26;
		vec2 cell = floor(cg);
		vec2 cf = abs(fract(cg) - 0.5);
		float dv = nc_hash2(cell + seed) * 0.45 + texture(nz_a, cell * 0.027 + seed).r * 0.55 + (1.0 - x) * 0.2;
		float th = dis * 1.5 - 0.15;
		float gone = step(dv, th);
		float edge = step(dv, th + 0.13) * (1.0 - gone);
		float sq = step(max(cf.x, cf.y), 0.36);
		col = mix(col, c_ink.rgb, edge);
		a *= (1.0 - gone) * mix(1.0, sq, edge);
		add *= 1.0 - dis;
	}
	// ---- 光晕（加色）：贴着锥身的一圈蓝
	float fall = 1.0 - smoothstep(PAD * 0.55, PAD, abs(y));
	add += (c_body.rgb * exp(-max(od, 0.0) * 2.4) * 0.30 + c_light.rgb * exp(-max(od, 0.0) * 8.0) * 0.25) * alive * fall * (1.0 - dis);
	a *= opac;
	add *= 1.0 - hollow;
	ALBEDO = col * a + add * (1.0 - a) * opac;
	ALPHA = a;
}
