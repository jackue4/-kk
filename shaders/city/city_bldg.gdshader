shader_type spatial;
// 涩谷关卡的楼（scripts/city/）：完整楼体（烘好的外墙 / 屋顶）和打坏后的体素块共用这一个。
// 窗户 / 幕墙 / 店面全是按物体坐标算出来的花纹，所以完整网格和体素网格接得严丝合缝。
// UV2 = (楼号, 面的种类)：0 外墙 1 屋顶 2 室内（楼板 / 内墙 / 柱）3 断面（打碎露出的混凝土）
// 楼表纹理 bdata：每栋三格 (底, 顶, 层高, 样式) (r, g, b, 种子) (截断高, -, -, -)，见 city_world.gd 的 _bdata_row
// 完整楼网格（use_state）：块状态图 cstate 里体素化了的块、以及这栋楼截断高以上的部分不画（体素网格 / 坍塌体接手）
// 坍塌体（body_cut > -1e4）：反过来只留截断高以上
render_mode depth_draw_opaque, cull_back;
// 12-09 晚用户：「天空过曝、三渲二的感觉有点弱，强化日漫赛璐璐风」→ 光照换成游戏里那套两段式（每盏平行光只有亮 / 不亮两档，
// 暗部 = 环境光的蓝紫、不发黑；环境 / 主光在 city_level.gd 的 _cel_env 里配）。玻璃不再靠引擎反射（环境反射关了）：
// 按反射方向画一张「天 + 对面楼剪影」的渐变，再加动画背景里玻璃楼常见的斜向高光带
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform sampler2D bdata : filter_nearest;
uniform sampler2D cstate : filter_nearest;
uniform sampler2D signs : filter_linear_mipmap_anisotropic, repeat_disable;   // 店面招牌图集 4×32 块（手写颜色一样按 sRGB 原值取）
uniform bool use_state = false;
uniform float st_half = 72.0;
uniform float st_y0 = -16.0;
uniform int st_layers = 40;
uniform float body_cut = -100000.0;
uniform int body_bid = -1;              // 坍塌体借用整块体素网格时：只留这栋楼的面
uniform float clip_y = -100000.0;       // 坍塌体：这个世界高度以下不画（被「吃进」下面的断面里）
uniform float shop_glow = 0.9;
uniform float ceil_glow = 1.1;
uniform float dust = 0.0;               // 坍塌体蒙一层灰
// 下面手写的颜色都是「屏幕上看到的颜色」（sRGB），Forward+ 的 ALBEDO 要线性值 → 最后统一转一遍；兼容渲染器（网页）把 ALBEDO 当 sRGB，关掉
uniform bool srgb_in = true;
uniform float pop_b = 0.22;             // 外墙固有色提亮（两段光照下受光面 ≈ 固有色本身，原来的配色是按写实光照挑的，偏灰）
uniform float pop_s = 1.12;             // 外墙固有色加饱和
uniform vec3 refl_hor = vec3(0.82, 0.88, 0.95);    // 玻璃里反的天：地平线 → 天顶（往灰拉一点：录像里幕墙是灰蓝）
uniform vec3 refl_zen = vec3(0.46, 0.62, 0.86);
uniform vec3 refl_city = vec3(0.44, 0.48, 0.56);   // 玻璃里反的对面楼（剪影以下）

varying flat int v_id;
varying flat int v_kind;
varying vec3 v_lp;
varying vec3 v_ln;
varying float v_wy;

void vertex() {
	v_id = int(UV2.x + 0.5);
	v_kind = int(UV2.y + 0.5);
	v_lp = VERTEX;
	v_ln = NORMAL;
	v_wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

float h11(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
// 玻璃：斜着看是画出来的反光（refl：天 + 对面楼剪影 + 斜高光，fragment 里按反射方向算好），正对着看透进去一点暗的室内 + 天花板一排灯。
// tint = 这栋楼玻璃的色调，hv / hv2 = 这块玻璃的随机数（每块深浅差一点，像一格格涂的）
void glass(vec3 tint, vec3 refl, float hv, float hv2, float fres, float fv, float u, inout vec3 alb, inout vec3 emit, float k) {
	float see = (1.0 - fres) * mix(0.08, 0.42, hv2);
	vec3 inner = vec3(0.15, 0.18, 0.27) * (0.8 + 0.5 * hv2);
	vec3 tn = tint / max(max(tint.r, max(tint.g, tint.b)), 0.05);
	vec3 a = refl * mix(vec3(1.0), tn, 0.30) * mix(0.86, 1.04, hv);
	a = mix(a, inner, see);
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

void fragment() {
	if (v_wy < clip_y) {
		discard;
	}
	int row = (v_id / 256) * 3;
	vec4 A = texelFetch(bdata, ivec2(v_id % 256, row), 0);
	vec4 C = texelFetch(bdata, ivec2(v_id % 256, row + 1), 0);
	vec3 q = v_lp - normalize(v_ln) * 0.25;     // 往面里面退一点再看属于哪一块
	bool body = body_cut > -10000.0;
	if (body && (q.y < body_cut || (body_bid >= 0 && v_id != body_bid))) {
		discard;
	}
	// 截断高以上（倒下去的那段归坍塌体画）：完整网格和体素网格都不画 —— 体素块不用等重排就先藏起来
	if (!body && q.y > texelFetch(bdata, ivec2(v_id % 256, row + 2), 0).x) {
		discard;
	}
	if (use_state) {
		vec3 cc = floor(vec3(q.x, q.y - st_y0, q.z) / 8.0);
		int ix = int(cc.x + st_half);
		int iz = int(cc.z + st_half);
		int iy = int(cc.y);
		int w = int(st_half * 2.0);
		if (ix >= 0 && iz >= 0 && ix < w && iz < w && iy >= 0 && iy < st_layers) {
			if (texelFetch(cstate, ivec2(ix, iz + iy * w), 0).r > 0.5) {
				discard;
			}
		}
	}
	float base = A.x;
	float fh = max(A.z, 3.0);
	int style = int(A.w + 0.5);
	vec3 col = cel_pop(C.rgb, pop_b, pop_s);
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
		float aau = fwidth(u);
		float aav = fwidth(v) / fh;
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
		// 整栋楼每几层一段反光强弱不同（远看幕墙有一段段的深浅，不是一整块均匀的浅蓝）
		float zone = h21(vec2(floor(fi / mix(3.0, 7.0, h11(seed * 5.0))), seed * 9.0));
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
			glass(col * mix(0.85, 1.08, zone), refl * mix(0.9, 1.05, zone), hv, mix(hv2, zone, 0.5), fres, fv, u, alb, emit, 1.0);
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
			glass(glass_t, refl, hv, mix(h11(hv * 91.0), zone, 0.4), fres, fv, u, alb, emit, g);
			alb = mix(alb, col * 0.75, mull * g);
			metal *= 1.0 - mull;
		} else if (style == 4) {
			// 竖向格栅（铝板竖条 + 后面深色玻璃）
			float bu = u / 0.75;
			float fin = band(fract(bu), 0.18, aau / 0.75);
			float glz4 = 1.0 - fin;
			float hv4 = h21(vec2(floor(bu), fi) + seed * 7.0);
			glass(glass_t * 0.8, refl * 0.9, hv4, zone, fres, fv, u, alb, emit, 1.0);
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
			} else {
				rough = 0.85;
				glass(glass_t, refl, hv, h11(hv * 53.0), fres, fv, u, alb, emit, win);
			}
			// 窗洞的进深：上沿 / 一侧一条阴影（窗是凹进墙里的）
			float ins = max(smoothstep(0.74, 0.76, fv), smoothstep(0.5 + ww * 0.5 - 0.07, 0.5 + ww * 0.5 - 0.05, cu)) * win;
			alb *= 1.0 - 0.45 * ins;
			metal *= 1.0 - 0.6 * ins;
		}
		// 一楼店面（对照录像）：店与店之间一根柱子；玻璃是深色反光的、里面透出暖光 / 货架 / 海报，有的拉着卷帘门；
		// 玻璃上面一条暗的雨棚阴影，再上面是招牌（图集里随机一块，灯箱微微发光）
		if (fi < 0.5 && v > -0.6 && style != 0) {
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
				glass(vec3(0.55, 0.60, 0.66), refl * 0.62, hv, 0.9, fres, sv * 1.3, u, alb, emit, glz);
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
			alb = mix(alb, vec3(0.20, 0.21, 0.22), mull);
			// 柱子：外墙本色
			alb = mix(alb, wall0 * 0.9, pil * step(sv, 0.71));
			metal = mix(metal, 0.0, pil);
			// 雨棚 / 招牌下沿的阴影
			float sof = smoothstep(0.70, 0.71, sv) * (1.0 - smoothstep(0.77, 0.78, sv));
			alb = mix(alb, vec3(0.16, 0.16, 0.17), sof);
			metal = mix(metal, 0.0, sof);
			rough = mix(rough, 0.9, sof);
			// 招牌：图集 4 列 × 32 行
			float sb = smoothstep(0.775, 0.785, sv) * (1.0 - smoothstep(0.975, 0.985, sv));
			if (sb > 0.0) {
				int k = int(hv2 * 127.99);
				float sx = clamp((su - 0.03) / 0.94, 0.0, 1.0);
				float sy = clamp((sv - 0.78) / 0.20, 0.0, 1.0);
				vec2 suv = vec2((float(k % 4) + 1.0 - sx) / 4.0, (float(k / 4) + 1.0 - sy) / 32.0);
				vec3 sc = texture(signs, suv).rgb;
				// 招牌两端留一点边（灰色金属框）
				float edge = 1.0 - step(0.03, su) * step(su, 0.97);
				sc = mix(sc, vec3(0.55, 0.56, 0.58), edge);
				alb = mix(alb, sc, sb);
				emit += pow(sc, vec3(2.2)) * 0.28 * sb * (1.0 - edge);
				rough = mix(rough, 0.4, sb);
				metal = mix(metal, 0.0, sb);
			}
		}
		if (v < -0.2) {
			alb = col * 0.45;
			metal = 0.0;
			rough = 0.9;
			emit = vec3(0.0);
		}
	} else if (v_kind == 0 || v_kind == 1) {
		// ---------- 屋顶 ----------
		float g = h11(seed * 19.0);
		vec3 rc = g < 0.35 ? vec3(0.50, 0.58, 0.54) : (g < 0.7 ? vec3(0.66, 0.66, 0.64) : vec3(0.58, 0.56, 0.55));
		rc = mix(rc, col, 0.15);
		vec2 t = p.xz / 1.2;
		float grid = max(band(fract(t.x), 0.02, fwidth(t.x)), band(fract(t.y), 0.02, fwidth(t.y)));
		alb = rc * (0.9 + 0.15 * vnoise(p.xz * 0.25)) * (1.0 - 0.08 * grid);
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
	alb = mix(alb, vec3(0.62, 0.6, 0.57), dust);
	ALBEDO = srgb_in ? pow(max(alb, vec3(0.0)), vec3(2.2)) : alb;
	// 光照是 cel_light 自己算的：引擎的高光 / 金属反射都关掉（粗糙度 1 也是「场景」的记号：描边按场景线画）
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = emit * (1.0 - dust);
}
