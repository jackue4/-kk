shader_type spatial;
// 涩谷关卡的楼（scripts/city/）：完整楼体（烘好的外墙 / 屋顶），平时挂的完好版 / 远景版材质（city_world_scene.gd）。
// 挨过打的楼格由 DK 换成 city_bldg_dk.gdshader（#include city_bldg.gdshaderinc，DK_HIDE），DK 体素四边形用 city_dk.gdshader。
// 合并说明（2026-12-12）：origin/develop 把本文件改成只 #include city_bldg.gdshaderinc；本地 PF 优化（PF-52c / PF-55h 的 far_win / far_wall、
// CITY_FAR 对照变体）还没并进 .gdshaderinc，这里暂时保留完整的本地版本（画法 = .gdshaderinc 去掉 DK_QUAD / DK_HIDE 分支 + 上述 PF 改动）。
// 2026-12-12 删老体素破坏：只给老系统用的裁切段（块状态图 cstate / body_state、截断高 discard、坍塌体 body_cut / clip_y / dust）删掉，
// 原来的 CITY_INTACT 变体（剔掉那段 discard）跟着没有了：完好版和 mat_bldg 现在是同一份代码。
// 窗户 / 幕墙 / 店面全是按物体坐标算出来的花纹，所以完整网格和 DK 体素四边形接得严丝合缝。
// UV2 = (楼号, 面的种类)：0 外墙 1 屋顶 2 室内（楼板 / 内墙 / 柱）3 断面（打碎露出的混凝土）
// 楼表纹理 bdata：每栋三格 (底, 顶, 层高, 样式) (r, g, b, 种子) (空, 能拆 = 1, -, -)，见 city_world_scene.gd 的 _bdata_row
render_mode depth_draw_opaque, cull_back;
// 12-09 晚用户：「天空过曝、三渲二的感觉有点弱，强化日漫赛璐璐风」→ 光照换成游戏里那套两段式（每盏平行光只有亮 / 不亮两档，
// 暗部 = 环境光的蓝紫、不发黑；环境 / 主光在 city_level.gd 的 _cel_env 里配）。玻璃不再靠引擎反射（环境反射关了）：
// 按反射方向画一张「天 + 对面楼剪影」的渐变，再加动画背景里玻璃楼常见的斜向高光带
#define CEL_BAND
#include "res://shaders/cel/cel_light.gdshaderinc"
#include "res://shaders/city/city_front.gdshaderinc"
#include "res://shaders/city_up/cu_bldg.gdshaderinc"

uniform sampler2D bdata : filter_nearest;
uniform sampler2D signs : filter_linear_mipmap_anisotropic, repeat_disable;   // 店面招牌图集 4×32 块（手写颜色一样按 sRGB 原值取）
uniform float shop_glow = 0.9;
uniform float ceil_glow = 1.1;
// 下面手写的颜色都是「屏幕上看到的颜色」（sRGB），Forward+ 的 ALBEDO 要线性值 → 最后统一转一遍；兼容渲染器（网页）把 ALBEDO 当 sRGB，关掉
uniform bool srgb_in = true;
uniform float pop_b = 0.22;             // 外墙固有色提亮（两段光照下受光面 ≈ 固有色本身，原来的配色是按写实光照挑的，偏灰）
uniform float pop_s = 1.12;             // 外墙固有色加饱和
uniform vec3 refl_hor = vec3(0.82, 0.88, 0.95);    // 玻璃里反的天：地平线 → 天顶（往灰拉一点：录像里幕墙是灰蓝）
uniform vec3 refl_zen = vec3(0.46, 0.62, 0.86);
uniform vec3 refl_city = vec3(0.44, 0.48, 0.56);   // 玻璃里反的对面楼（剪影以下）
// PF-52c（2026-12-10 用户同意的 Web 档远景减量）：外墙片元离镜头 far_win.x → far_win.y 米之间，程序窗户 / 店面淡成 far_wall 的平均色，
// 再远只算 far_wall。y = 0（默认，桌面档）整段关掉，画面和改前一样。只在 Web / 手机档由 city_world.gd 设。
// 变体 CITY_FAR（只算 far_wall）给外圈合并网格和远处镜像用：它们所有片元都在 far_win.y 以外，两边算的是同一个函数，切换无跳变。
// PF-55h D：远景改用完好版材质的同一份着色器 + far_win = (-2, -1)，下面 wf 恒为 1，和 CITY_FAR 同一个函数、同一组 GL 程序；
// CITY_FAR 只在对照开关 --pf55h-baseline(-d) 下由 city_world_scene.gd 拼进源码。
uniform vec2 far_win = vec2(0.0);

varying flat int v_id;
varying flat int v_kind;
varying vec3 v_lp;
varying vec3 v_ln;

void vertex() {
	v_id = int(UV2.x + 0.5);
	v_kind = int(UV2.y + 0.5);
	v_lp = VERTEX;
	v_ln = NORMAL;
}

float h11(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
// 12-14 氛围实验（scripts/city/city_mood.gd）：下面这组默认值 = 原来的白天，换氛围时由 city_mood 统一设
uniform float m_lit_win = 0.0;                     // 亮着灯的窗占几成（黄昏 / 夜里）
uniform vec3 m_win_a = vec3(1.0, 0.78, 0.46);      // 亮窗的两种灯色：暖黄 / 冷白
uniform vec3 m_win_b = vec3(0.82, 0.92, 1.0);
uniform float m_win_glow = 1.0;
// 12-14 负责人：「楼也不要反射的效果，不要玻璃反射」→ 玻璃不映天 / 对面楼 / 斜高光，换成一块平涂的玻璃色（rgb 颜色、a = 1 全换；0 = 原来画出来的反光）
uniform vec4 m_glass_flat = vec4(0.62, 0.70, 0.86, 0.0);
uniform vec3 m_grad_lo = vec3(1.0);                // 外墙从楼脚到高处乘一道渐变（楼脚吃街上的光、高处吃天光）
uniform vec3 m_grad_hi = vec3(1.0);
uniform float m_grad_h = 70.0;
uniform float m_fresh = 0.0;                       // CO-01 海边清爽配色：1 = 外墙往奶白提、屋顶换浅色防水层；0 = 原样
uniform float m_sign_glow = 0.28;                  // 店面招牌灯箱
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
// 玻璃：斜着看是画出来的反光（refl：天 + 对面楼剪影 + 斜高光，fragment 里按反射方向算好），正对着看透进去一点暗的室内 + 天花板一排灯。
// tint = 这栋楼玻璃的色调，hv / hv2 = 这块玻璃的随机数（每块深浅差一点，像一格格涂的）
// lh = 这格窗亮不亮灯的随机数（幕墙按三四格一组给：一段一段亮，不是满墙一格一格的花点；> 1 = 永远不亮）
void glass(vec3 tint, vec3 refl, float lh, float hv, float hv2, float fres, float fv, float u, inout vec3 alb, inout vec3 emit, float k) {
	float see = (1.0 - fres) * mix(0.08, 0.42, hv2);
	vec3 inner = vec3(0.15, 0.18, 0.27) * (0.8 + 0.5 * hv2);
	vec3 tn = tint / max(max(tint.r, max(tint.g, tint.b)), 0.05);
	vec3 a = refl * mix(vec3(1.0), tn, 0.30) * mix(0.86, 1.04, hv);
	a = mix(a, inner, see);
	// 亮着灯的窗（12-14 氛围）：一格一格平涂的暖黄 / 冷白，上半亮（天花板的灯）、下半暗一档（桌椅的剪影），有的拉着半截百叶
	// 远了（一个像素盖住大半格窗）淡成「平均亮了几成」：不闪、不出摩尔纹
	float lod = smoothstep(0.35, 1.1, fwidth(u));
	float on = mix(step(lh, m_lit_win), m_lit_win * step(lh, 1.0), lod);
	if (on > 0.001) {
		vec3 lc = mix(m_win_a, m_win_b, step(0.74, fract(lh * 61.7 + 0.3)));
		float sil = mix(0.55, 1.0, step(0.30 + 0.2 * hv, fv));
		float blind = 1.0 - 0.22 * step(0.5, fract(fv * 12.0)) * step(0.7, fract(lh * 91.3)) * (1.0 - lod);
		vec3 room = lc * mix(sil * blind, 0.85, lod) * mix(0.80, 1.0, hv2);
		a = mix(a, room, 0.82 * on);
		emit += pow(room, vec3(2.2)) * m_win_glow * k * mix(0.55, 1.0, 1.0 - fres) * on;
	}
	alb = mix(alb, a, k);
	// 天花板上的日光灯（每层顶上一条，1.2 米一盏），透进去才看得到
	float cl = smoothstep(0.88, 0.89, fv) * (1.0 - smoothstep(0.93, 0.94, fv));
	float lamp = step(0.3, fract(u / 1.2)) * step(fract(u / 1.2), 0.85);
	emit += vec3(0.85, 0.92, 1.0) * cl * lamp * see * 1.6 * step(0.22, hv2) * k;
}

// 线框：x 在 [0,1) 的格子里离两边 w 以内为 1（抗锯齿）
float band(float x, float w, float aa) {
	float d = min(x, 1.0 - x);
	return 1.0 - smoothstep(w - aa, w + aa, d);
}

// CL-01：店面 12 种，招牌图集里第 k 块是第 k % 12 种店的
int shop_kind(float h) { return int(h * 11.99); }
int shop_sign(float h, float h2) { return front_on > 0.5 ? shop_kind(h) + 12 * int(h2 * 9.99) : int(h2 * 127.99); }
// 玻璃幕墙的楼，七成底层也开店
bool has_shop(int style, float seed) { return style != 0 || (front_on > 0.5 && h11(seed * 77.0) > 0.3); }
// 店面：sv = 一层里的高度 0~1，su = 这间店里的横向 0~1
vec4 shop_tex(float h, float su, float sv, vec2 dx, vec2 dy) {
	return textureGrad(front_t, vec3(clamp(1.0 - (su - 0.022) / 0.956, 0.004, 0.996), clamp(1.0 - (sv - 0.02) / 0.69, 0.004, 0.996), float(shop_kind(h))), dx, dy);
}

// PF-52c 远处外墙的廉价版：窗格 / 竖梃 / 店面细节按面积取平均色，只留每层的楼板线和窗带横条（远看还有楼层节奏），
// 反光（天 + 对面楼剪影 + 斜高光带）照近处算好的 refl 用，一楼招牌照近处同一套取图集（远处 mip 自然就是平均色）。
void far_wall(int style, vec3 col, vec3 refl, vec3 glass_t, float seed, float zone, float fres, float fv, float fi,
		float v, float u, float fh, float aav, vec2 f_dx, vec2 f_dy, out vec3 alb, out vec3 emit) {
	emit = vec3(0.0);
	float see = (1.0 - fres) * 0.25;
	vec3 inner = vec3(0.15, 0.18, 0.27);
	vec3 gt = glass_t / max(max(glass_t.r, max(glass_t.g, glass_t.b)), 0.05);
	vec3 gl = mix(refl * mix(vec3(1.0), gt, 0.30) * 0.95, inner, see);
	float cov = 0.0;      // 窗占这一层的面积（城市氛围的亮窗按面积取平均）
	if (style == 0) {
		vec3 tint = col * mix(0.85, 1.08, zone);
		vec3 tn = tint / max(max(tint.r, max(tint.g, tint.b)), 0.05);
		vec3 a = mix(refl * mix(0.9, 1.05, zone) * mix(vec3(1.0), tn, 0.30) * 0.95, inner, see);
		float span = 1.0 - smoothstep(0.12 - aav, 0.12 + aav, fv);
		alb = mix(a, mix(col, vec3(0.78, 0.80, 0.82), 0.6) * 0.85, span);
		alb = mix(alb, vec3(0.84, 0.86, 0.88), 0.07);          // 竖梃 / 装饰条约占 7%
		cov = (1.0 - span) * 0.93;
	} else if (style == 2) {
		float g = smoothstep(0.30 - aav, 0.30 + aav, fv) * (1.0 - smoothstep(0.88 - aav, 0.88 + aav, fv));
		alb = mix(col * 0.96, gl, g * 0.95);
		cov = g * 0.95;
	} else if (style == 4) {
		float slab = 1.0 - smoothstep(0.08 - aav, 0.08 + aav, fv);
		vec3 a = mix(gl * 0.85, col, 0.36);                     // 铝板竖条约占 36%
		alb = mix(a, col * 0.7, slab * 0.64);
		cov = (1.0 - slab) * 0.64;
	} else {
		float ww = style == 3 ? 0.42 : 0.55;
		float wy = smoothstep(0.26 - aav, 0.26 + aav, fv) * (1.0 - smoothstep(0.82 - aav, 0.82 + aav, fv));
		float fy = smoothstep(0.23 - aav, 0.23 + aav, fv) * (1.0 - smoothstep(0.85 - aav, 0.85 + aav, fv));
		alb = col * 0.96 * (1.0 - 0.06 * band(fv, 0.03, aav));
		alb = mix(alb, vec3(0.80, 0.81, 0.82), fy * 0.06);      // 窗框
		// 窗：约两成拉着窗帘，其余是玻璃；窗洞进深的阴影按面积压一点
		vec3 win = mix(gl, vec3(0.78, 0.74, 0.66) * 0.75, 0.22) * 0.9;
		alb = mix(alb, win, wy * ww);
		cov = wy * ww;
	}
	// 城市氛围（city_mood.gd）：亮着灯的窗取平均（m_lit_win 默认 0 = 和原来一样）
	// 12-16 手机档也有夜了：亮哪几扇和近处同一个规律（win_lamp），太远淡成平均，不闪
	if (m_lit_win > 0.001) {
		float lh;
		float on = win_lamp(u, 3.0, fi, seed, m_lit_win, fwidth(u), lh) * cov;
		vec3 room = mix(m_win_a, m_win_b, step(0.84, fract(lh * 61.7 + 0.3))) * 0.76;
		alb = mix(alb, room, 0.82 * on);
		emit += pow(room, vec3(2.2)) * m_win_glow * mix(0.55, 1.0, 1.0 - fres) * on;
	}
	if (fi < 0.5 && v > -0.6 && has_shop(style, seed)) {
		float sv = clamp(v / fh, 0.0, 1.0);
		float glz = smoothstep(0.05, 0.07, sv) * (1.0 - smoothstep(0.69, 0.71, sv));
		vec3 shop = mix(refl * 0.62 * 0.95, inner, (1.0 - fres) * 0.5);
		alb = mix(alb, mix(shop, vec3(0.68, 0.69, 0.70), 0.09), glz * 0.95);
		emit += pow(vec3(0.40, 0.37, 0.33), vec3(2.2)) * shop_glow * 0.42 * glz * (1.0 - fres);
		if (front_on > 0.5) {
			float hs = h21(vec2(floor(u / 7.8), 3.0) + seed * 5.0);
			vec4 ft = shop_tex(hs, fract(u / 7.8), sv, f_dx, f_dy);
			front_put(ft, m_glass_flat, step(0.02, m_lit_win), vec3(0.0), m_win_glow * 0.62, front_glow, smoothstep(0.01, 0.03, sv) * (1.0 - smoothstep(0.70, 0.715, sv)), alb, emit);
		}
		float sof = smoothstep(0.70, 0.71, sv) * (1.0 - smoothstep(0.77, 0.78, sv));
		alb = mix(alb, vec3(0.16, 0.16, 0.17), sof);
		float sb = smoothstep(0.775, 0.785, sv) * (1.0 - smoothstep(0.975, 0.985, sv));
		if (sb > 0.0) {
			float su = fract(u / 7.8);
			float hv2 = h21(vec2(floor(u / 7.8), 9.0) + seed * 3.0);
			int k = shop_sign(h21(vec2(floor(u / 7.8), 3.0) + seed * 5.0), hv2);
			float sx = clamp((su - 0.03) / 0.94, 0.0, 1.0);
			float sy = clamp((sv - 0.78) / 0.20, 0.0, 1.0);
			vec2 suv = vec2((float(k % 4) + 1.0 - sx) / 4.0, (float(k / 4) + 1.0 - sy) / 32.0);
			vec3 sc = texture(signs, suv).rgb;
			float edge = 1.0 - step(0.03, su) * step(su, 0.97);
			sc = mix(sc, vec3(0.55, 0.56, 0.58), edge);
			alb = mix(alb, sc, sb);
			emit += pow(sc, vec3(2.2)) * m_sign_glow * sb * (1.0 - edge);
		}
	}
	alb *= mix(m_grad_lo, m_grad_hi, smoothstep(0.0, m_grad_h, v));
	if (v < -0.2) {
		alb = col * 0.45;
		emit = vec3(0.0);
	}
}

void fragment() {
	int row = (v_id / 256) * 3;
	vec4 A = texelFetch(bdata, ivec2(v_id % 256, row), 0);
	vec4 C = texelFetch(bdata, ivec2(v_id % 256, row + 1), 0);
	float base = A.x;
	float fh = max(A.z, 3.0);
	int style = int(A.w + 0.5);
	vec3 col = cel_pop(C.rgb, pop_b, pop_s);
	col = mix(col, mix(col, vec3(0.98, 0.95, 0.90), 0.34) * 1.05, m_fresh);
	float seed = C.a;
	vec3 n = normalize(v_ln);
	vec3 p = v_lp;

	vec3 alb = col;
	float rough = 0.85;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	float spec = 0.5;

	if (v_kind == 0 && abs(n.y) < 0.5) {
		// ---------- 外墙 ----------
		float u = abs(n.x) > 0.5 ? p.z * sign(n.x) : -p.x * sign(n.z);
		float v = p.y - (base + 1.0);
		float fi = floor(v / fh);
		float fv = fract(v / fh);
		// CU-01：裙楼、墙面贴图、玻璃色调（cu_on = 0 时什么都不改，见 shaders/city_up/cu_bldg.gdshaderinc）
		vec3 col0;
		vec4 gflat;
		int style0 = style;
		float bh = A.y - base;
		cu_pre(seed, bh, u, v, fi, style, col, col0, gflat, m_glass_flat);
		float aau = fwidth(u);
		float aav = fwidth(v) / fh;
		// CL-01 贴图的求导：连续坐标上算，格子边上不出缝（店面一张 7.46 米 × 0.69 层高）
		vec2 d_u = vec2(dFdx(u), dFdy(u));
		vec2 d_v = vec2(dFdx(v), dFdy(v)) / fh;
		vec2 f_dx = vec2(d_u.x / 7.457, d_v.x / 0.69);
		vec2 f_dy = vec2(d_u.y / 7.457, d_v.y / 0.69);
		// 窗玻璃在白天是反着天光的亮灰蓝（录像里几乎没有黑洞洞的窗）
		vec3 glass_t = mix(vec3(0.50, 0.58, 0.66), vec3(0.60, 0.66, 0.72), h11(seed * 7.0));
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
		// 画出来的反光：反射方向朝上 = 天（地平线浅 → 天顶蓝），朝下 / 低于对面楼的剪影 = 楼的灰蓝
		vec3 wnr = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 wvw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 rr = reflect(-wvw, wnr);
		float az = atan(rr.z, rr.x);
		float skl = 0.03 + 0.24 * h21(vec2(floor(az * 9.0 + seed * 3.0), seed * 5.0));
		float above = smoothstep(skl - 0.012, skl + 0.012, rr.y);
		vec3 refl = mix(refl_city * (0.92 + 0.1 * h21(vec2(floor(az * 9.0 + seed * 3.0), 2.0))), mix(refl_hor, refl_zen, smoothstep(0.02, 0.75, rr.y)), above);
		// 斜高光带：一宽一窄两条，45° 斜着扫过整面玻璃（一部分楼有）
		float dg = (u * 0.85 + p.y) / 22.0 + seed * 7.3;
		float fd = fract(dg);
		float aad = fwidth(dg) + 0.002;
		float streak = (1.0 - smoothstep(0.0, aad, abs(fd - 0.22) - 0.040)) + 0.8 * (1.0 - smoothstep(0.0, aad, abs(fd - 0.31) - 0.010));
		refl = mix(refl, vec3(0.94, 0.97, 1.0), clamp(streak, 0.0, 1.0) * 0.6 * step(0.3, h11(seed * 41.0)));
		refl = mix(refl, gflat.rgb, gflat.a);
		// 整栋楼每几层一段反光强弱不同（远看幕墙有一段段的深浅，不是一整块均匀的浅蓝）
		float zone = h21(vec2(floor(fi / mix(3.0, 7.0, h11(seed * 5.0))), seed * 9.0));
		// PF-52c：wf = 远处平均色的份量（0 = 原样细节）；CITY_FAR 变体恒为 1，下面整段细节编译期就去掉了
#ifdef CITY_FAR
		float wf = 1.0;
#else
		float wf = far_win.y > 0.0 ? smoothstep(far_win.x, far_win.y, length(VERTEX)) : 0.0;
#endif
		if (wf < 1.0) {
		if (style == 0) {
			// 玻璃幕墙：1.5 米一格竖梃、楼板处一条不透明的层间带
			float bay = 1.5;
			float bu = u / bay;
			float cell = floor(bu);
			float hv = h21(vec2(cell, fi) + seed * 31.0);
			float mull = band(fract(bu), 0.03, aau / bay);
			// 每隔几格一根粗的白色竖向装饰条（录像里 TSUTAYA / 写字楼的竖线很醒目）
			float fins = mix(3.0, 6.0, h11(seed * 13.0));
			mull = max(mull, band(fract(u / (bay * fins)), 0.045 / fins, aau / (bay * fins)) * step(0.4, h11(seed * 29.0)));
			float span = 1.0 - smoothstep(0.12 - aav, 0.12 + aav, fv);
			float hv2 = h21(vec2(cell * 0.31 + fi * 0.77, seed));
			glass(col0 * mix(0.85, 1.08, zone), refl * mix(0.9, 1.05, zone), h21(vec2(floor(cell / mix(2.0, 5.0, h11(seed * 23.0)) + fi * 0.37), fi) + seed * 3.7), hv, mix(hv2, zone, 0.5), fres, fv, u, alb, emit, 1.0);
			if (front_on > 0.5) {
				float hc = fract(hv * 13.7 + hv2);
				vec4 ft = front_cell(15, hc < 0.55 ? int(hc * 20.0) % 2 * 4 : int(hc * 7.99), vec2(1.0 - fract(bu), 1.0 - fv), vec2(d_u.x / bay, d_v.x), vec2(d_u.y / bay, d_v.y));
				ft.rgb *= mix(vec3(1.0), col / max(max(col.r, max(col.g, col.b)), 0.05), 0.35) * mix(0.90, 1.06, zone) * mix(0.95, 1.04, hv);
				float lh0;
				float on0 = win_lamp(u, bay, fi, seed, m_lit_win, length(d_u), lh0) * win_fall(fv);
				front_put(ft, gflat, on0, mix(m_win_a, m_win_b, step(0.84, fract(lh0 * 61.7 + 0.3))), m_win_glow * 0.8, 0.05, 1.0, alb, emit);
			}
			spec = 0.7;
			vec3 frame = vec3(0.84, 0.86, 0.88);
			alb = mix(alb, mix(col, vec3(0.78, 0.80, 0.82), 0.6) * 0.85, span);
			metal = mix(metal, 0.3, span);
			rough = mix(rough, 0.3, span);
			alb = mix(alb, frame, mull);
			metal = mix(metal, 0.5, mull);
			rough = mix(rough, 0.35, mull);
		} else if (style == 2) {
			// 横向带窗
			float bu = u / 1.8;
			float g = smoothstep(0.30 - aav, 0.30 + aav, fv) * (1.0 - smoothstep(0.88 - aav, 0.88 + aav, fv));
			float mull = band(fract(bu), 0.025, aau / 1.8);
			float hv = h21(vec2(floor(bu), fi) + seed * 17.0);
			alb = col * (0.92 + 0.08 * vnoise(p.xz * 0.3 + p.y));
			rough = 0.8;
			glass(glass_t, refl, h21(vec2(floor(bu / 3.0 + fi * 0.41), fi) + seed * 5.1), hv, mix(h11(hv * 91.0), zone, 0.4), fres, fv, u, alb, emit, g);
			if (front_on > 0.5) {
				vec4 ft = front_cell(14, int(fract(hv * 7.31) * 7.99), vec2(1.0 - fract(bu), 1.0 - (fv - 0.30) / 0.58), vec2(d_u.x / 1.8, d_v.x / 0.58), vec2(d_u.y / 1.8, d_v.y / 0.58));
				float lh2;
				float on2 = win_lamp(u, 1.8, fi, seed, m_lit_win, length(d_u), lh2) * win_fall((fv - 0.30) / 0.58);
				front_put(ft, gflat, on2, mix(m_win_a, m_win_b, step(0.84, fract(lh2 * 61.7 + 0.3))), m_win_glow * 0.8, 0.05, g, alb, emit);
				alb *= 1.0 - 0.20 * g * smoothstep(0.83, 0.85, fv);
				alb *= 1.0 - 0.10 * (1.0 - g) * smoothstep(0.26, 0.30, fv) * (1.0 - smoothstep(0.30, 0.31, fv));
			}
			alb = mix(alb, col * 0.75, mull * g);
			metal *= 1.0 - mull;
		} else if (style == 4) {
			// 竖向格栅（铝板竖条 + 后面深色玻璃）
			float bu = u / 0.75;
			float fin = band(fract(bu), 0.18, aau / 0.75);
			float glz4 = 1.0 - fin;
			float hv4 = h21(vec2(floor(bu), fi) + seed * 7.0);
			glass(glass_t * 0.8, refl * 0.9, h21(vec2(floor(bu / 6.0 + fi * 0.29), fi) + seed * 6.3), hv4, zone, fres, fv, u, alb, emit, 1.0);
			if (front_on > 0.5) {
				float b4 = u / 1.5;
				float h4 = h21(vec2(floor(b4), fi) + seed * 7.0);
				vec4 ft = front_cell(15, int(h4 * 7.99), vec2(1.0 - fract(b4), 1.0 - fv), vec2(d_u.x / 1.5, d_v.x), vec2(d_u.y / 1.5, d_v.y));
				float lh4;
				float on4 = win_lamp(u, 1.5, fi, seed, m_lit_win, length(d_u), lh4) * win_fall(fv);
				front_put(ft, gflat, on4, m_win_a, m_win_glow * 0.8, 0.05, 1.0, alb, emit);
			}
			alb = mix(alb, col * (0.95 + 0.1 * h11(floor(bu))), fin);
			metal = mix(metal, 0.45, fin);
			rough = mix(rough, 0.4, fin);
			float slab = 1.0 - smoothstep(0.08 - aav, 0.08 + aav, fv);
			alb = mix(alb, col * 0.7, slab * glz4);
		} else {
			// 实墙开窗（1）/ 小店铺（3）
			float bay = style == 3 ? 2.4 : mix(2.6, 3.6, h11(seed * 3.0));
			float bu = u / bay;
			float cu = fract(bu);
			float ww = style == 3 ? 0.42 : 0.55;
			float wx = smoothstep(0.5 - ww * 0.5 - aau / bay, 0.5 - ww * 0.5 + aau / bay, cu) * (1.0 - smoothstep(0.5 + ww * 0.5 - aau / bay, 0.5 + ww * 0.5 + aau / bay, cu));
			float wy = smoothstep(0.26 - aav, 0.26 + aav, fv) * (1.0 - smoothstep(0.82 - aav, 0.82 + aav, fv));
			float win = wx * wy;
			float hv = h21(vec2(floor(bu), fi) + seed * 13.0);
			// 窗框：比窗大一圈
			float ww2 = ww + 0.06;
			float fx = smoothstep(0.5 - ww2 * 0.5 - aau / bay, 0.5 - ww2 * 0.5 + aau / bay, cu) * (1.0 - smoothstep(0.5 + ww2 * 0.5 - aau / bay, 0.5 + ww2 * 0.5 + aau / bay, cu));
			float fy = smoothstep(0.23 - aav, 0.23 + aav, fv) * (1.0 - smoothstep(0.85 - aav, 0.85 + aav, fv));
			float frame = fx * fy - win;
			vec3 wall = col * (0.9 + 0.12 * vnoise(vec2(u, p.y) * 0.35)) * (1.0 - 0.06 * band(fv, 0.03, aav));
			alb = wall;
			alb = mix(alb, vec3(0.80, 0.81, 0.82), clamp(frame, 0.0, 1.0));
			if (hv < 0.22) {
				// 拉了窗帘的窗
				alb = mix(alb, vec3(0.78, 0.74, 0.66) * 0.75, win);
				rough = mix(0.85, 0.7, win);
				// 窗帘后面亮着灯：整块窗帘透出暖光（12-14 氛围）
				float con = step(fract(hv * 37.7), m_lit_win * 1.4);
				emit += pow(m_win_a * vec3(1.0, 0.86, 0.70) * 0.85, vec3(2.2)) * m_win_glow * 0.8 * win * con;
			} else {
				rough = 0.85;
				glass(glass_t, refl, fract(hv * 17.31 + 0.11), hv, h11(hv * 53.0), fres, fv, u, alb, emit, win);
			}
			if (front_on > 0.5) {
				float w3 = ww + 0.10;
				vec2 f3 = vec2(1.0 - (cu - 0.5 + w3 * 0.5) / w3, 1.0 - (fv - 0.17) / 0.71);
				float in3 = step(0.0, f3.x) * step(f3.x, 1.0) * step(0.0, f3.y) * step(f3.y, 1.0);
				int id3 = int(h11(seed * 87.0) * 3.99) + 4 * int(fract(hv * 19.3) * 3.99);
				vec4 ft = front_cell(12 + id3 / 8, id3 % 8, f3, vec2(d_u.x / (bay * w3), d_v.x / 0.71), vec2(d_u.y / (bay * w3), d_v.y / 0.71));
				float lh3;
				float on3 = win_lamp(u, bay, fi, seed, m_lit_win * 1.25, length(d_u), lh3) * win_fall((fv - 0.26) / 0.56);
				alb = wall;
				emit = vec3(0.0);
				front_put(ft, gflat, on3, mix(m_win_a, m_win_b, step(0.86, fract(lh3 * 61.7))), m_win_glow * 0.8, 0.05, in3, alb, emit);
				// 窗台往下一道影子，墙根一圈淡淡的勒脚线
				alb *= 1.0 - 0.16 * step(0.0, f3.x) * step(f3.x, 1.0) * smoothstep(0.125, 0.135, fv) * (1.0 - smoothstep(0.165, 0.175, fv));
			}
			// 窗洞的进深：上沿 / 一侧一条阴影（窗是凹进墙里的）
			float ins = (front_on > 0.5 ? 0.45 : 1.0) * max(smoothstep(0.74, 0.76, fv), smoothstep(0.5 + ww * 0.5 - 0.07, 0.5 + ww * 0.5 - 0.05, cu)) * win;
			alb *= 1.0 - 0.45 * ins;
			metal *= 1.0 - 0.6 * ins;
		}
		// 一楼店面（对照录像）：店与店之间一根柱子；玻璃是深色反光的、里面透出暖光 / 货架 / 海报，有的拉着卷帘门；
		// 玻璃上面一条暗的雨棚阴影，再上面是招牌（图集里随机一块，灯箱微微发光）
		if (fi < 0.5 && v > -0.6 && has_shop(style, seed)) {
			float sv = clamp(v / fh, 0.0, 1.0);
			float shop_w = 7.8;
			float cellu = floor(u / shop_w);
			float su = fract(u / shop_w);
			float hv = h21(vec2(cellu, 3.0) + seed * 5.0);
			float hv2 = h21(vec2(cellu, 9.0) + seed * 3.0);
			float pil = band(su, 0.022, aau / shop_w);
			float glz = smoothstep(0.05, 0.07, sv) * (1.0 - smoothstep(0.69, 0.71, sv)) * (1.0 - pil);
			float mull = band(fract(u / 2.6), 0.02, aau / 2.6) * glz;
			bool shutter = hv < 0.09;
			vec3 wall0 = alb;
			if (shutter) {
				float rib = band(fract(v * 6.0), 0.18, fwidth(v * 6.0));
				alb = mix(alb, vec3(0.68, 0.69, 0.70) * (1.0 - 0.2 * rib), glz);
				metal = mix(metal, 0.4, glz);
				rough = mix(rough, 0.45, glz);
			} else {
				float m0 = metal;
				glass(vec3(0.55, 0.60, 0.66), refl * 0.62, 2.0, hv, 0.9, fres, sv * 1.3, u, alb, emit, glz);
				// 店里：暖光的底子 + 货架（彩色竖条）+ 下面的柜台暗
				vec3 warm = mix(vec3(1.0, 0.82, 0.58), vec3(0.90, 0.95, 1.0), step(0.6, hv));
				// 货架：只有一部分店有、一格格的深浅（不要彩虹条）
				float sh_on = step(0.45, hv2);
				float shelf = step(0.35, fract(u * 0.9 + hv * 9.0)) * smoothstep(0.12, 0.16, sv) * (1.0 - smoothstep(0.48, 0.52, sv)) * sh_on;
				float tier = band(fract(sv * 9.0), 0.08, fwidth(sv * 9.0));
				vec3 goods = mix(vec3(0.55), vec3(h11(floor(u * 0.9) + hv), h11(floor(u * 0.9) * 1.3 + 2.0), h11(floor(u * 0.9) + 5.0)), 0.35);
				vec3 inner = warm * (0.30 + 0.35 * smoothstep(0.4, 0.65, sv)) * (1.0 - 0.5 * shelf) + goods * shelf * 0.25 * (1.0 - tier);
				float see = (1.0 - fres) * 0.9;
				emit += pow(inner, vec3(2.2)) * shop_glow * 0.55 * glz * see * (1.0 - mull);
				// 玻璃上贴的海报 / 菜单
				float post = step(0.6, hv2) * step(0.08, su) * step(su, 0.26) * step(0.22, sv) * step(sv, 0.55);
				vec3 pc = vec3(h11(hv2 * 31.0), h11(hv2 * 57.0), h11(hv2 * 83.0));
				alb = mix(alb, mix(vec3(0.95), pc, 0.7), post);
				metal = mix(metal, 0.0, post);
				rough = mix(rough, 0.6, post);
				metal = mix(metal, m0, 0.0);
			}
			if (front_on > 0.5) {
				vec4 ft = shop_tex(hv, su, sv, f_dx, f_dy);
				float sk = smoothstep(0.015, 0.025, sv) * (1.0 - smoothstep(0.70, 0.71, sv)) * (1.0 - pil);
				alb = wall0;
				emit = vec3(0.0);
				front_put(ft, gflat, step(0.02, m_lit_win), vec3(0.0), m_win_glow * 0.62, front_glow, sk, alb, emit);
				alb *= 1.0 - 0.28 * sk * smoothstep(0.655, 0.70, sv);          // 雨棚压下来的影子
				mull = 0.0;
			}
			alb = mix(alb, vec3(0.20, 0.21, 0.22), mull);
			// 柱子：外墙本色
			alb = mix(alb, wall0 * 0.9, pil * step(sv, 0.71));
			metal = mix(metal, 0.0, pil);
			// 雨棚 / 招牌下沿的阴影
			float sof = smoothstep(0.70, 0.71, sv) * (1.0 - smoothstep(0.77, 0.78, sv));
			alb = mix(alb, front_on > 0.5 ? mix(col, vec3(0.30, 0.32, 0.40), 0.55) : vec3(0.16, 0.16, 0.17), sof);
			metal = mix(metal, 0.0, sof);
			rough = mix(rough, 0.9, sof);
			// 招牌：图集 4 列 × 32 行
			float sb = smoothstep(0.775, 0.785, sv) * (1.0 - smoothstep(0.975, 0.985, sv));
			if (sb > 0.0) {
				int k = shop_sign(h21(vec2(floor(u / 7.8), 3.0) + seed * 5.0), hv2);
				float sx = clamp((su - 0.03) / 0.94, 0.0, 1.0);
				float sy = clamp((sv - 0.78) / 0.20, 0.0, 1.0);
				vec2 suv = vec2((float(k % 4) + 1.0 - sx) / 4.0, (float(k / 4) + 1.0 - sy) / 32.0);
				vec3 sc = texture(signs, suv).rgb;
				// 招牌两端留一点边（灰色金属框）
				float edge = 1.0 - step(0.03, su) * step(su, 0.97);
				sc = mix(sc, vec3(0.55, 0.56, 0.58), edge);
				alb = mix(alb, sc, sb);
				emit += pow(sc, vec3(2.2)) * m_sign_glow * sb * (1.0 - edge);
				rough = mix(rough, 0.4, sb);
				metal = mix(metal, 0.0, sb);
			}
		}
		alb *= mix(m_grad_lo, m_grad_hi, smoothstep(0.0, m_grad_h, v));
		if (v < -0.2) {
			alb = col * 0.45;
			metal = 0.0;
			rough = 0.9;
			emit = vec3(0.0);
		}
		}	// wf < 1.0
		if (wf > 0.0) {
			vec3 fa;
			vec3 fe;
			far_wall(style, col, refl, glass_t, seed, zone, fres, fv, fi, v, u, fh, aav, f_dx, f_dy, fa, fe);
			alb = mix(alb, fa, wf);
			emit = mix(emit, fe, wf);
		}
		cu_post(seed, bh, style0, col0, n, u, v, fi, fh, alb, emit);
	} else if (v_kind == 0 || v_kind == 1) {
		// ---------- 屋顶 ----------
		float g = h11(seed * 19.0);
		vec3 rc = g < 0.35 ? vec3(0.50, 0.58, 0.54) : (g < 0.7 ? vec3(0.66, 0.66, 0.64) : vec3(0.58, 0.56, 0.55));
		rc = mix(rc, g < 0.30 ? vec3(0.58, 0.78, 0.70) : (g < 0.62 ? vec3(0.87, 0.88, 0.89) : (g < 0.84 ? vec3(0.90, 0.84, 0.76) : vec3(0.66, 0.76, 0.84))), m_fresh);
		rc = mix(rc, col, 0.15);
		rc = cu_roof(rc, seed, p.xz);
		vec2 t = p.xz / 1.2;
		float grid = max(band(fract(t.x), 0.02, fwidth(t.x)), band(fract(t.y), 0.02, fwidth(t.y)));
		alb = rc * mix(0.9 + 0.15 * vnoise(p.xz * 0.25), 0.97 + 0.04 * step(0.5, vnoise(p.xz * 0.12)), m_fresh) * (1.0 - mix(0.08, 0.05, m_fresh) * grid);
		rough = 0.92;
	} else if (v_kind == 2) {
		// ---------- 室内 ----------
		if (n.y > 0.5) {
			vec2 t = p.xz / 0.6;
			float grid = max(band(fract(t.x), 0.03, fwidth(t.x)), band(fract(t.y), 0.03, fwidth(t.y)));
			alb = vec3(0.60, 0.57, 0.52) * (1.0 - 0.12 * grid);
			rough = 0.6;
		} else if (n.y < -0.5) {
			// 天花板 + 一排排日光灯
			alb = vec3(0.86, 0.86, 0.84);
			vec2 t = vec2(p.x / 2.4, p.z / 3.0);
			vec2 f = fract(t);
			float lamp = step(0.38, f.x) * step(f.x, 0.62) * step(0.15, f.y) * step(f.y, 0.85);
			emit = vec3(1.0, 0.98, 0.92) * lamp * ceil_glow;
			rough = 0.9;
		} else {
			alb = vec3(0.74, 0.72, 0.68) * (0.92 + 0.1 * vnoise(p.xz * 2.0 + p.y));
			rough = 0.9;
		}
	} else {
		// ---------- 断面：粗糙混凝土 + 一点钢筋锈斑 ----------
		float nz = vnoise(p.xz * 3.1 + p.y * 2.3) * 0.6 + vnoise(p.zy * 7.0 + p.x) * 0.4;
		alb = vec3(0.58, 0.56, 0.53) * (0.7 + 0.45 * nz);
		alb = mix(alb, vec3(0.35, 0.22, 0.15), step(0.86, vnoise(p.xy * 9.0 + p.z * 5.0)) * 0.6);
		rough = 1.0;
	}
	ALBEDO = srgb_in ? pow(max(alb, vec3(0.0)), vec3(2.2)) : alb;
	// 光照是 cel_light 自己算的：引擎的高光 / 金属反射都关掉（粗糙度 1 也是「场景」的记号：描边按场景线画）
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = emit;
}
