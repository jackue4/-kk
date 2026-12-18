// SF-BOSS 登场的天空转场（负责人 2026-12-16 给的参考图：空间像一间由网格玻璃板拼成的大房子，一格格翻过去就换成了另一片天）。se_gate.gd 用。
// 一颗跟着镜头的大球，画的是「原来的天」（算法抄 city_sky.gdshader 的白天那部分，两边要对得上；参数从关卡的天空材质拷过来），盖在已经换好颜色的真天空前面：
//   黑洞阶段：天和云被 hub 那一点拽弯、拧成漩涡、越来越暗；
//   转场阶段：视线打在一个盒子上（正面墙 / 顶 / 两侧），按格子从裂口那里往外：描线 → 亮成半透明的蓝玻璃（带网点）→ 翻过去 → 露出后面的新天 → 线慢慢碎掉。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform bool lite = false;
uniform float t = 0.0;
uniform vec3 hub = vec3(0.0, 0.45, -0.9);
uniform float suck = 0.0;             // 0~1 拽得多狠
uniform float twist = 0.0;            // 拧了多少弧度（一直涨）
uniform float dark = 0.0;
uniform float front = -1.0;           // 转场推到多远（盒子上的距离，0~3.6）；< 0 = 还没开始
uniform float lines_k = 1.0;
uniform vec2 ring = vec2(-1.0, 0.0);      // 裂口震出来的一圈空间波：离 hub 多少弧度、多强（把云推着走）
uniform vec3 ax_x = vec3(1.0, 0.0, 0.0);      // 盒子：右
uniform vec3 ax_z = vec3(0.0, 0.0, -1.0);     // 盒子：正面墙那边
uniform vec3 sun_d = vec3(0.35, 0.8, 0.45);
uniform vec3 c_line : source_color = vec3(0.45, 0.88, 1.0);
uniform vec3 c_glass : source_color = vec3(0.36, 0.62, 1.0);
uniform vec3 c_vio : source_color = vec3(0.46, 0.22, 1.0);
// 原来的天
uniform vec3 zenith = vec3(0.13, 0.40, 0.88);
uniform vec3 horizon = vec3(0.56, 0.76, 0.96);
uniform vec3 haze = vec3(0.70, 0.83, 0.97);
uniform vec3 ground_c = vec3(0.60, 0.67, 0.78);
uniform float cloud_cover = 0.45;
uniform float cloud_edge = 0.03;
uniform float cloud_scale = 0.30;
uniform vec2 cloud_off = vec2(0.13, 0.71);
uniform vec3 cloud_lit = vec3(0.98, 0.985, 1.0);
uniform vec3 cloud_mid = vec3(0.84, 0.89, 0.98);
uniform vec3 cloud_dark = vec3(0.62, 0.69, 0.89);
uniform vec3 halo_col = vec3(0.30, 0.27, 0.20);
uniform float halo_pow = 60.0;
uniform float grad_pow = 0.5;

const vec3 HALF = vec3(1.0, 0.80, 1.0);
const float CELL = 0.2;

varying vec3 v_w;

void vertex() {
	vec3 w = CAMERA_POSITION_WORLD + VERTEX;
	v_w = w;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
}

float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453); }

vec3 lin(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

vec3 old_sky(vec3 d) {
	float h = d.y;
	float sdot = dot(d, sun_d);
	vec3 sky = mix(horizon, zenith, pow(clamp(h, 0.0, 1.0), grad_pow));
	sky = mix(sky, haze, exp(-max(h, 0.0) * 18.0) * 0.35);
	if (h < 0.0) {
		sky = mix(haze, ground_c, clamp(-h * 4.0, 0.0, 1.0));
	}
	sky += halo_col * pow(max(sdot, 0.0), halo_pow);
	if (h > 0.01) {
		vec2 uv = d.xz / (h + 0.08) * cloud_scale * 0.18 + cloud_off;
		vec2 wq = vec2(texture(cloud_noise, uv * 0.37 + 0.11).r, texture(cloud_noise, uv * 0.37 + 0.53).r) - 0.5;
		uv += wq * 0.12;
		float a = texture(cloud_noise, uv).r;
		float b = texture(cloud_noise, uv * 2.1 + 0.37).r;
		float c = texture(cloud_noise, uv * 4.7 + 0.71).r;
		float n = a * 0.62 + b * 0.26 + c * 0.12;
		float cov = cloud_cover - 0.06 * (1.0 - smoothstep(0.05, 0.35, h));
		float aa = fwidth(n) * 0.8;
		float dens = smoothstep(cov - aa, cov + cloud_edge + aa, n);
		vec2 so = normalize(sun_d.xz + 1e-4) * 0.02;
		float m0 = a * 0.72 + b * 0.28;
		float m1 = texture(cloud_noise, uv + so).r * 0.72 + texture(cloud_noise, (uv + so) * 2.1 + 0.37).r * 0.28;
		float m2 = texture(cloud_noise, uv + so * 2.5).r * 0.72 + texture(cloud_noise, (uv + so * 2.5) * 2.1 + 0.37).r * 0.28;
		float lit = clamp(0.6 + (m0 - (m1 * 0.6 + m2 * 0.4)) * 7.0, 0.0, 1.0);
		float thick = smoothstep(cov + 0.06, cov + 0.30, m0);
		float shade = clamp(lit * (1.0 - thick * 0.5) + 0.18, 0.0, 1.0);
		vec3 cc = mix(cloud_dark, cloud_mid, smoothstep(0.40, 0.43, shade));
		cc = mix(cc, cloud_lit, smoothstep(0.62, 0.65, shade));
		cc = mix(cc, horizon, (1.0 - smoothstep(0.02, 0.25, h)) * 0.22);
		sky = mix(sky, cc, dens * smoothstep(0.01, 0.12, h));
	}
	return sky + vec3(1.0, 0.95, 0.85) * pow(max(sdot, 0.0), 900.0) * 3.0;
}

// 视线打在盒子的哪（地也算一面）：xyz = 落点，face 0 正 / 背墙 · 1 侧墙 · 2 顶 / 地
vec3 box_hit(vec3 l, out float face) {
	vec3 k = HALF / max(abs(l), vec3(1e-4));
	float m = min(k.x, min(k.y, k.z));
	face = m == k.z ? 0.0 : (m == k.x ? 1.0 : 2.0);
	return l * m;
}

void fragment() {
	vec3 rd = normalize(v_w - CAMERA_POSITION_WORLD);
	// ---------- 被黑洞拽弯 ----------
	float th = acos(clamp(dot(rd, hub), -1.0, 1.0));
	vec3 d = rd;
	float rg = ring.y > 0.001 ? exp(-pow((th - ring.x) / 0.085, 2.0)) * ring.y : 0.0;
	if (suck > 0.001) {
		float rot = twist * exp(-th * 2.1) / (th + 0.35);
		float pull = 1.0 + suck * 0.9 * exp(-th * 2.4);
		vec3 tx = normalize(rd - hub * cos(th) + vec3(1e-5));
		vec3 ty = cross(hub, tx);
		float th2 = clamp(th * pull - rg * 0.16 * sin((th - ring.x) * 30.0 + 0.8), 0.0, 3.1);
		d = hub * cos(th2) + (tx * cos(rot) + ty * sin(rot)) * sin(th2);
		float lo = smoothstep(0.0, 0.10, rd.y);
		d.y = mix(rd.y, max(d.y, 0.035), lo);
		d = normalize(d);
	}
	vec3 sky = old_sky(d);
	if (suck > 0.001) {
		vec3 hx = normalize(cross(hub, vec3(0.0, 1.0, 0.0)));
		vec3 hy = cross(hx, hub);
		float an = atan(dot(rd, hy), dot(rd, hx)) / 6.2831853;
		float lg = log(th + 0.05);
		float n1 = texture(nz_b, vec2(an * 2.0 + lg * 0.60 + twist * 0.05, lg * 0.42 + t * 0.30)).r;
		float n2 = texture(nz_a, vec2(an * 5.0 + lg * 1.30 + twist * 0.08, lg * 0.40 + t * 0.48)).r;
		float nr = exp(-th * 1.7);
		sky = mix(sky, sky * vec3(0.42, 0.34, 0.80), suck * (0.35 + 0.65 * nr));
		sky += mix(c_vio, vec3(0.80, 0.86, 1.0), n2 * nr) * pow(smoothstep(0.50, 0.90, n1 * 0.55 + n2 * 0.5), 1.5) * suck * nr * 0.85 * smoothstep(-0.02, 0.08, rd.y);
	}
	// 压暗：往靛紫里沉，留着云的明暗，不发灰
	float lum = dot(sky, vec3(0.30, 0.50, 0.20));
	vec3 deep = mix(vec3(0.020, 0.016, 0.085), vec3(0.27, 0.19, 0.54), smoothstep(0.20, 1.0, lum));
	deep *= 0.62 + 0.55 * exp(-th * 1.5);                              // 离裂口越远越黑，光都压在中间
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	deep = deep * 1.35 + vec3(0.050, 0.034, 0.085);                    // 网页 / 手机渲染器暗部会糊成黑的：提一档
#endif
	deep += c_vio * 0.30 * exp(-th * 2.6);
	sky = mix(sky, deep, dark * (0.80 + 0.15 * smoothstep(1.6, 0.2, th)));
	sky += mix(c_vio, vec3(0.80, 0.90, 1.0), 0.55) * rg * 0.85 + c_line * exp(-pow((th - ring.x + 0.10) / 0.02, 2.0)) * ring.y * 0.35;
	vec3 col = sky;
	float al = 1.0;
	if (front >= 0.0) {
		// ---------- 一格格翻过去 ----------
		vec3 l = vec3(dot(rd, ax_x), rd.y, dot(rd, ax_z));
		float face;
		vec3 hp = box_hit(l, face);
		vec2 uv = face < 0.5 ? hp.xy : (face < 1.5 ? hp.zy : hp.xz);
		float fsd = face < 0.5 ? sign(hp.z) : (face < 1.5 ? sign(hp.x) : sign(hp.y));
		vec2 gi = floor(uv / CELL);
		vec2 q = fract(uv / CELL) - 0.5;
		vec2 id = gi + vec2(face * 37.0 + fsd * 11.0, face * 13.0);
		float h = h2(id);
		float hb = h2(id + 4.7);
		// 这一格的中心离裂口多远
		vec2 mc = (gi + 0.5) * CELL;
		vec3 c3 = face < 0.5 ? vec3(mc, hp.z) : (face < 1.5 ? vec3(hp.x, mc.y, mc.x) : vec3(mc.x, hp.y, mc.y));
		float f0;
		vec3 hc = box_hit(vec3(dot(hub, ax_x), hub.y, dot(hub, ax_z)), f0);
		float dist = length(c3 - hc);
		float u = (front - dist * 0.92 - (h - 0.5) * 0.62) / 0.74;         // < 0 没到 · 0~1 正在翻 · > 1 翻完
		vec2 px = fwidth(uv / CELL);
		px = min(px, vec2(0.25));
		float pw = max(px.x, px.y);
		// 1. 描线：先于翻面跑出来，一截一截的
		float ln_on = smoothstep(-1.15, -0.45, u) * (1.0 - smoothstep(1.2, 3.4, u + h * 0.9));
		float lw = 0.016 + pw * 0.75;
		float gx = smoothstep(lw, lw * 0.25, 0.5 - abs(q.x));
		float gy = smoothstep(lw, lw * 0.25, 0.5 - abs(q.y));
		float sx = h2(vec2(floor(uv.x / CELL + 0.5), gi.y) + face * 7.0 + 1.3);
		float sy = h2(vec2(gi.x, floor(uv.y / CELL + 0.5)) + face * 5.0 + 8.9);
		float gone = smoothstep(0.9, 3.0, u);                              // 翻完以后线碎成一截截短杠
		float dash = max(gx * step(gone * 1.25, sx) * smoothstep(0.5, 0.5 - 0.3 * gone - 0.01, abs(q.y)), gy * step(gone * 1.25, sy) * smoothstep(0.5, 0.5 - 0.3 * gone - 0.01, abs(q.x)));
		float glow = (exp(-(0.5 - abs(q.x)) * 26.0) + exp(-(0.5 - abs(q.y)) * 26.0)) * 0.16 * (1.0 - gone);
		vec3 add = c_line * (dash * 1.05 + glow) * ln_on * lines_k;
		// 盒子的棱：墙和顶 / 墙和墙相接的地方一道亮的
		vec3 hq = abs(hp) / HALF;
		float m2 = max(min(hq.x, hq.y), max(min(hq.y, hq.z), min(hq.x, hq.z)));
		add += vec3(0.85, 0.96, 1.0) * smoothstep(0.988 - pw * 0.1, 0.999, m2) * smoothstep(-0.7, 0.0, u) * (1.0 - smoothstep(1.6, 3.2, u)) * 1.1 * lines_k;
		// 2. 亮成玻璃 → 3. 翻过去
		float lit = smoothstep(-0.45, 0.10, u);
		float flip = smoothstep(0.22 + 0.2 * hb, 0.80 + 0.2 * hb, u);
		float wdt = cos(flip * 1.5708);
		float hor = step(0.5, hb);
		float qa = mix(q.x, q.y, hor);
		float qb = mix(q.y, q.x, hor);
		float side = h > 0.5 ? 1.0 : -1.0;                                  // 绕一条边翻，不是绕中线
		float qq = (qa + 0.5 * side) * side;                             // 0 在转轴边 → 1
		float persp = 1.0 + flip * (1.0 - wdt) * 0.35 * qq;
		bool on_pane = qq < wdt && abs(qb) * 1.0 < 0.5 * persp && flip < 0.995;
		// 玻璃面：网点 + 一道斜的反光
		vec2 dq = q * (lite ? 14.0 : 20.0);
		dq.x += 0.5 * mod(floor(dq.y), 2.0);
		float dot_r = 0.16 + 0.30 * h;
		float dots = smoothstep(dot_r, dot_r - 0.12 - pw * 8.0, length(fract(dq) - 0.5)) * (1.0 - smoothstep(0.02, 0.06, pw));
		float sheen = smoothstep(0.10, 0.0, abs(fract(q.x * 0.7 + q.y * 0.5 + h + u * 0.6) - 0.5) - 0.06);
		vec3 gls = c_glass * (0.55 + 0.45 * h) + c_line * (0.34 * dots + 0.22 * sheen);
		if (on_pane) {
			float g = lit * (0.40 + 0.46 * hb);
			col = mix(sky, gls * (0.75 + 0.35 * sin(u * 9.0 + h * 6.0) * step(u, 0.4)), g);
			float eg = min(min(qq, wdt - qq), 0.5 - abs(qb));
			col += vec3(0.80, 0.95, 1.0) * smoothstep(0.035 + pw, 0.0, eg) * lit * 0.95;
			al = mix(1.0, 0.72, flip);
			col *= al;
		} else {
			// 露出来了：新天 + 还挂着的一层很淡的玻璃
			float rest = (1.0 - smoothstep(0.9, 1.9, u + hb * 0.5)) * step(0.55, h);
			col = gls * 0.28 * rest;
			al = 0.22 * rest;
		}
		col += add;
	}
	ALBEDO = lin(col);
	ALPHA = al;
}
