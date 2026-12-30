// 涩谷关卡的楼（scripts/city/）：完整楼体（烘好的外墙 / 屋顶）和打坏后的体素块共用这一份画法。
// 2026-12-10 DK（scripts/destruct_kit/，DK-01 第 8 节）起拆成 include，几个变体共用同一段上色代码（窗格按坐标算，接得严丝合缝）：
//   city_bldg.gdshader     完整楼（完好版 / 远景版）：共用远窗渐变，避免受损时同一面墙突然恢复窗格
//   city_bldg_dk.gdshader  #define DK_HIDE：完整楼网格挨过打以后换上，已经换成 DK 体素画的 8 米块、DK 截断高以上丢掉（dk_hide.gdshaderinc）。
//                          DK 楼号 = 涩谷楼号（dk_src_city.gd 一栋楼一个部件），直接用 UV2.x；不能拆的外圈楼（楼表第三格 y = 0）传 0
//   city_dk.gdshader       #define DK_QUAD：DK 体素四边形（dk_quad.gdshaderinc），哪栋楼按面往里退半米查 DK 栅格 dk_bid；
//                          循环世界的邻格复制体靠 dk_shift 平移（上色仍按原位置：花纹和邻格的完整楼对得上）
// 窗户 / 幕墙 / 店面全是按物体坐标算出来的花纹，所以完整网格和体素网格接得严丝合缝。
// UV2 = (楼号, 面的种类)：0 外墙 1 屋顶 2 室内（楼板 / 内墙 / 柱）3 断面（打碎露出的混凝土）
// 楼表纹理 bdata：每栋三格 (底, 顶, 层高, 样式) (r, g, b, 种子) (空, 能拆 = 1, -, -)，见 city_world_scene.gd 的 _bdata_row
// 2026-12-12 删老体素破坏：老系统的块状态图（cstate / use_state）、截断高 discard、坍塌体（body_cut / body_bid / clip_y / dust）删掉，
// 挨打 / 截断 / 下落全由 DK 的 dk_hide / dk_quad 做
#ifdef DK_QUAD
render_mode skip_vertex_transform, depth_draw_opaque, cull_back;
#else
render_mode depth_draw_opaque, cull_back;
#endif
#include "res://shaders/city/hb_cap.gdshaderinc"
// 12-09 晚用户：「天空过曝、三渲二的感觉有点弱，强化日漫赛璐璐风」→ 光照换成游戏里那套两段式（每盏平行光只有亮 / 不亮两档，
// 暗部 = 环境光的蓝紫、不发黑；环境 / 主光在 city_level.gd 的 _cel_env 里配）。玻璃不再靠引擎反射（环境反射关了）：
// 按反射方向画一张「天 + 对面楼剪影」的渐变，再加动画背景里玻璃楼常见的斜向高光带
#define CEL_BAND
#define HB_REACH
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
#include "res://shaders/city/city_front.gdshaderinc"
#include "res://shaders/city/hb_center.gdshaderinc"
#include "res://shaders/city/hb_projection.gdshaderinc"
#include "res://shaders/city/hb_echo.gdshaderinc"
#include "res://shaders/city_up/cu_bldg.gdshaderinc"
#ifdef DK_QUAD
#include "res://shaders/destruct_kit/dk_quad.gdshaderinc"
#endif
#ifdef DK_HIDE
#include "res://shaders/destruct_kit/dk_hide.gdshaderinc"
#endif
#if defined(HB_LITE) && !defined(DK_QUAD)
#include "res://shaders/destruct_kit/dk_split.gdshaderinc"
#endif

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

// PF-112：零表示桌面保留细节，负区间表示合批远景。受损楼与体素也要按实际视距淡出，否则接缝两侧色调不同。
uniform vec2 far_win = vec2(0.0);

varying flat int v_id;
varying flat int v_kind;
varying vec3 v_lp;
varying vec3 v_ln;
#ifdef HB_LITE
#include "res://shaders/city/city_bldg_lite_row.gdshaderinc"
#endif

#ifdef DK_QUAD
uniform sampler2D dk_bid : filter_nearest;   // DK 占地栅格（RG8 = u16 楼号，只有能拆的楼），dk_r0 = 第 0 格的世界米
uniform ivec2 dk_r0 = ivec2(0);
uniform ivec2 dk_rsz = ivec2(1);
uniform vec3 dk_shift = vec3(0.0);           // 循环世界邻格复制体：整体平移（只挪画的位置，上色按原位置）

int dk_bid_at(vec3 q) {
	ivec2 px = ivec2(floor(q.xz)) - dk_r0;
	if (px.x < 0 || px.y < 0 || px.x >= dk_rsz.x || px.y >= dk_rsz.y) {
		return 0;
	}
	vec4 t = texelFetch(dk_bid, px, 0);
	return int(round(t.r * 255.0)) | (int(round(t.g * 255.0)) << 8);
}

void vertex() {
	// 平移放进视图矩阵：dk_vertex_main 按它算屏幕位置，dk_wp 仍是原位置
	mat4 vm = VIEW_MATRIX * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(dk_shift, 1.0));
	vec3 t_wp;
	vec3 t_n;
	int t_k;
	vec3 t_now;
	dk_vertex_main(INSTANCE_ID, VERTEX.xy, vm, VERTEX, NORMAL, t_wp, t_n, t_k, t_now);
	dk_wp = t_wp;
	dk_n = t_n;
	dk_kind = t_k;
	dk_now = t_now;
}
#else
void vertex() {
	v_id = int(UV2.x + 0.5);
	v_kind = int(UV2.y + 0.5);
	v_lp = VERTEX;
	v_ln = NORMAL;
#ifdef HB_LITE
	vec4 la;
	vec4 lc;
	vec4 lg;
	vec4 ls;
	vec3 lr;
	lite_row(v_id, la, lc, lg, ls, lr);
	v_la = la;
	v_lc = lc;
	v_lg = lg;
	v_ls = ls;
	v_lr = lr;
	v_lt = lite_trim(la, lc, NORMAL);
	v_lband = lite_band(v_id);
#endif
#ifdef DK_HIDE
	// 模型坐标 = 原位置（主格的楼挂在原点；邻格复制体的根偏 ±周期、网格顶点照旧是原位置）：
	// 邻格里也按同一张块状态图丢掉已经换成体素的块（邻格同样画 DK 四边形，见 city_dk.gd）
	int bld = texelFetch(bdata, ivec2(v_id % 256, (v_id / 256) * 3 + 2), 0).y > 0.5 ? v_id : 0;
	DK_HIDE_VERTEX(bld, VERTEX, NORMAL)
#ifdef HB_LITE
	if (dk_fall_bld < 0 && !dk_hit(bld)) {
		VERTEX = vec3(0.0);
	}
#endif
#elif defined(HB_LITE)
	if (dk_hit(v_id)) {
		VERTEX = vec3(0.0);
	}
#endif
}
#endif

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
// lh = 这格窗亮不亮灯的随机数（幕墙按三四格一组给：一段一段亮，不是满墙一格一格的花点；> 1 = 永远不亮）
void glass(vec3 tint, vec3 refl, float lh, float hv, float hv2, float fres, float fv, float u, inout vec3 alb, inout vec3 emit, float k) {
	float see = (1.0 - fres) * mix(0.08, 0.42, hv2);
	vec3 inner = (vec3(0.05, 0.04, 0.0) + refl * vec3(0.70, 0.78, 0.90)) * (0.8 + 0.5 * hv2);      // SCN-12：室内跟着反光的深浅走，白天不是黑洞，夜里照旧暗
	vec3 tn = tint / max(max(tint.r, max(tint.g, tint.b)), 0.05);
	vec3 a = refl * mix(vec3(1.0), tn, 0.30) * mix(0.86, 1.04, hv);
	a = mix(a, inner, see);
	// 亮着灯的窗（12-14 氛围）：一格一格平涂的暖黄 / 冷白，上半亮（天花板的灯）、下半暗一档（桌椅的剪影），有的拉着半截百叶
	// 远了（一个像素盖住大半格窗）淡成「平均亮了几成」：不闪、不出摩尔纹
	float lod = smoothstep(0.35, 1.1, fwidth(u));
	// Sill, ceiling shadow and roller shade are behind the exterior frame.
	float trim = (1.0-smoothstep(0.012,0.044,fv)) + 0.44*smoothstep(0.82,0.99,fv);
	float shade = step(0.61,hv2)*smoothstep(0.36+lh*0.45,0.4+lh*0.45,fv);
	a *= 1.0 - trim*0.22*(1.0-lod);
	a = mix(a, vec3(0.62,0.70,0.78), (1.0-lod)*shade*0.35);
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
bool has_shop(int style, float seed) { return style != 0 || front_on > 0.5; }
// 店面：sv = 一层里的高度 0~1，su = 这间店里的横向 0~1
vec4 shop_tex(float h, float su, float sv, vec2 dx, vec2 dy) {
	return textureGrad(front_t, vec3(clamp(1.0 - (su - 0.022) / 0.956, 0.004, 0.996), clamp(1.0 - (sv - 0.02) / 0.69, 0.004, 0.996), float(shop_kind(h))), dx, dy);
}

// PF-52c 远处外墙的廉价版：窗格 / 竖梃 / 店面细节按面积取平均色，只留每层的楼板线和窗带横条（远看还有楼层节奏），
// 反光（天 + 对面楼剪影 + 斜高光带）照近处算好的 refl 用，一楼招牌照近处同一套取图集（远处 mip 自然就是平均色）。
void far_wall(vec4 shop_row, float sv, int style, vec3 col, vec3 refl, vec3 glass_t, float seed, float zone, float fres, float fv, float fi,
		float v, float u, float fh, float aav, vec2 f_dx, vec2 f_dy, out vec3 alb, out vec3 emit) {
	emit = vec3(0.0);
	float see = (1.0 - fres) * 0.25;
	vec3 inner = vec3(0.05, 0.04, 0.0) + refl * vec3(0.70, 0.78, 0.90);
	vec3 gt = glass_t / max(max(glass_t.r, max(glass_t.g, glass_t.b)), 0.05);
	vec3 gl = mix(refl * mix(vec3(1.0), gt, 0.30) * 0.81, inner, see);
	float cov = 0.0;      // 窗占这一层的面积（城市氛围的亮窗按面积取平均）
	if (style == 0) {
		vec3 tint = col * mix(0.85, 1.08, zone);
		vec3 tn = tint / max(max(tint.r, max(tint.g, tint.b)), 0.05);
		vec3 a = mix(refl * mix(0.9, 1.05, zone) * mix(vec3(1.0), tn, 0.30) * 0.81, inner, see);
		float span = 1.0 - smoothstep(0.12 - aav, 0.12 + aav, fv);
		alb = mix(a, mix(col, vec3(0.78, 0.80, 0.82), 0.6) * 0.95, span);
		alb = mix(alb, vec3(0.84, 0.86, 0.88), 0.07);          // 竖梃 / 装饰条约占 7%
		cov = (1.0 - span) * 0.93;
	} else if (style == 2) {
		float g = smoothstep(0.30 - aav, 0.30 + aav, fv) * (1.0 - smoothstep(0.88 - aav, 0.88 + aav, fv));
		alb = mix(col * 0.985, gl, g * 0.95);
		cov = g * 0.95;
	} else if (style == 4) {
		float slab = 1.0 - smoothstep(0.08 - aav, 0.08 + aav, fv);
		vec3 a = mix(gl * 0.90, col, 0.36);                     // 铝板竖条约占 36%
		alb = mix(a, col * 0.84, slab * 0.64);
		cov = (1.0 - slab) * 0.64;
	} else {
		float ww = style == 3 ? 0.42 : 0.55;
		float wy = smoothstep(0.26 - aav, 0.26 + aav, fv) * (1.0 - smoothstep(0.82 - aav, 0.82 + aav, fv));
		float fy = smoothstep(0.23 - aav, 0.23 + aav, fv) * (1.0 - smoothstep(0.85 - aav, 0.85 + aav, fv));
		alb = col * 0.985 * (1.0 - 0.06 * band(fv, 0.03, aav));
		alb = mix(alb, col * 0.74, fy * 0.30);      // 窗框和窗洞的影子，按近处的平均深浅
		// 窗：约两成拉着窗帘，其余是玻璃；窗洞进深的阴影按面积压一点
		vec3 win = mix(gl, vec3(0.78, 0.80, 0.80), 0.22) * 0.92;
		alb = mix(alb, win, wy * ww);
		cov = wy * ww;
	}
	// Conserve the window-to-wall ratio as floors get smaller than a pixel.
	// A few vertical piers / mullions and cold/warm spans keep entire blocks
	// from turning into unbroken horizontal bands in the low-detail pass.
	float ash=fract(seed*37.252+.243);
	float pitch=style==0 ? 4.12 : (style==4 ? 2.80 : 3.26+ash*.92);
	float t=u/pitch+seed*71.53;
	float fill=style==0 ? .082 : (style==2 ? .124 : (style==4 ? .192 : .215));
	float blur=max(.0001,fwidth(t));
	float pier=1.-smoothstep(max(.0,fill-.5*blur),fill+.5*blur,abs(fract(t)-.5));
	pier=mix(pier,fill*2.,smoothstep(.48,1.,blur));
	float key=fract(dot(vec2(floor(t*.602),floor(.357*fi)),vec2(.371,.781))+seed*41.)-.5;
	vec3 frame=mix(vec3(.80,.84,.89),col,style==0?.24:.65);
	float rate=(1.-smoothstep(.42,1.21,blur));
	// SCN-12：竖柱只做淡淡一道，整楼不再另染色，换到远处画法时颜色和近处接得上。
	alb=mix(alb,frame,.20*cov*pier*rate);
	alb*=1.+cov*rate*(key*.10-.10*(pier-2.*fill))-.03*(1.-smoothstep(5.,23.,v));
	// 城市氛围（city_mood.gd）：亮着灯的窗取平均（m_lit_win 默认 0 = 和原来一样）
	// 12-16 手机档也有夜了：亮哪几扇和近处同一个规律（win_lamp），太远淡成平均，不闪
	if (m_lit_win > 0.001) {
		float lh;
		float on = win_lamp(u, 3.0, fi, seed, m_lit_win, fwidth(u), lh) * cov;
		vec3 room = mix(m_win_a, m_win_b, step(0.84, fract(lh * 61.7 + 0.3))) * 0.76;
		alb = mix(alb, room, 0.82 * on);
		emit += pow(room, vec3(2.2)) * m_win_glow * mix(0.55, 1.0, 1.0 - fres) * on;
	}
	if (sv < 3.0 && has_shop(style, seed)) {
		if (sv >= 0.0 && sv < 1.0) {
			float glz = smoothstep(0.05, 0.07, sv) * (1.0 - smoothstep(0.69, 0.71, sv));
			vec3 shop = mix(refl * 0.62 * 0.95, inner, (1.0 - fres) * 0.5);
			alb = mix(alb, mix(shop, vec3(0.68, 0.69, 0.70), 0.09), glz * 0.95);
			emit += pow(vec3(0.40, 0.37, 0.33), vec3(2.2)) * shop_glow * 0.42 * glz * (1.0 - fres);
			if (front_on > 0.5) {
				float hs = shop_row.y;
				vec4 ft = shop_tex(hs, shop_row.x, sv, f_dx, f_dy);
				front_put(ft, m_glass_flat, step(0.02, m_lit_win), vec3(0.0), m_win_glow * 0.62, front_glow, smoothstep(0.01, 0.03, sv) * (1.0 - smoothstep(0.70, 0.715, sv)), alb, emit);
			}
			float sof = smoothstep(0.70, 0.71, sv) * (1.0 - smoothstep(0.77, 0.78, sv));
			alb = mix(alb, mix(col, vec3(0.52, 0.58, 0.70), 0.45), sof);
			float sb = smoothstep(0.775, 0.785, sv) * (1.0 - smoothstep(0.975, 0.985, sv));
			if (sb > 0.0) {
				float su = shop_row.x;
				float hv2 = shop_row.z;
				int k = shop_sign(shop_row.y, hv2);
				float sx = clamp((su - 0.03) / 0.94, 0.0, 1.0);
				float sy = clamp((sv - 0.78) / 0.20, 0.0, 1.0);
				vec2 suv = vec2((float(k % 4) + 1.0 - sx) / 4.0, (float(k / 4) + 1.0 - sy) / 32.0);
				vec3 sc = front_on>.5 ? hb_letter(k,sx,sy,f_dx,f_dy) : texture(signs,suv).rgb;
				float edge = 1.0 - step(0.03, su) * step(su, 0.97);
				sc = mix(sc, vec3(0.55, 0.56, 0.58), edge);
				alb = mix(alb, sc, sb);
				emit += pow(sc, vec3(2.2)) * m_sign_glow * sb * (1.0 - edge);
			}
		}
		if (sv < 0.0 || sv > 1.5) {
			// 和近处一样：店面底下是石头墙脚，招牌以上到下一层楼板是实墙
			alb = sv < 0.0 ? mix(col, vec3(0.78, 0.77, 0.75), 0.55) * mix(0.90, 1.04, smoothstep(-1.13, -1.10, sv)) : col * 0.97;
			emit = vec3(0.0);
		}
	}
	alb *= mix(m_grad_lo, m_grad_hi, smoothstep(0.0, m_grad_h, v));
	if (v < -0.2) {
		alb = col * 0.76;
		emit = vec3(0.0);
	}
}

void fragment() {
#ifdef DK_QUAD
	if (DK_FALL_CLIP) {
		discard;
	}
	// 面往里退半米那一格是哪栋楼（封口面朝外退不到楼里时，往外再查一格）
	int f_id = dk_bid_at(dk_wp - dk_n * 0.5);
	if (f_id == 0) {
		f_id = dk_bid_at(dk_wp + dk_n * 0.5);
	}
	int f_kind = dk_kind;
	vec3 f_lp = dk_wp;
	vec3 f_ln = dk_n;
	int row = (f_id / 256) * 3;
	vec4 A = texelFetch(bdata, ivec2(f_id % 256, row), 0);
	vec4 C = texelFetch(bdata, ivec2(f_id % 256, row + 1), 0);
#else
#ifdef DK_HIDE
	if (DK_HIDE_DISCARD) {
		discard;
	}
#endif
	int f_id = v_id;
	int f_kind = v_kind;
	vec3 f_lp = v_lp;
	vec3 f_ln = v_ln;
	int row = (v_id / 256) * 3;
	vec4 A = texelFetch(bdata, ivec2(v_id % 256, row), 0);
	vec4 C = texelFetch(bdata, ivec2(v_id % 256, row + 1), 0);
#endif
	float base = A.x;
	float fh = max(A.z, 3.0);
	int style = int(A.w + 0.5);
	float lift = (A.w - float(style)) * 128.0;      // 坡上的楼：店面最多抬多少米，平地是 0（retail.gd，SCN-11）
	vec3 col = cel_pop(C.rgb, pop_b, pop_s);
	col = mix(col, vec3(0.98, 0.95, 0.90), 0.34 * m_fresh);
	float seed = C.a;
	vec3 n = normalize(f_ln);
	vec3 p = f_lp;
	// Only the sun-facing walls and roofs can receive this shadow. Bias the
	// tap outward past the conservative two-metre footprint of the wall.
	hb_solar_cut=0.;
	if(dot(n,hb_beam.xyz)>.015 && f_kind<2){
		hb_solar_cut=hb_street_beam(p.xz+n.xz*2.4,p.y,-VERTEX.z);
	}

	vec3 alb = col;
	HbFace finish=hb_face(p,NORMAL,mat3(INV_VIEW_MATRIX),length(VERTEX));
	float pane_k=0.;
	float rough = 0.85;
	float metal = 0.0;
	vec3 emit = vec3(0.0);
	float spec = 0.5;

	if (f_kind == 0 && abs(n.y) < 0.5) {
		// ---------- 外墙 ----------
		float u = abs(n.x) > 0.5 ? p.z * sign(n.x) : -p.x * sign(n.z);
		float v = p.y - (base + 1.0);
		vec4 shop_row=vec4(0.,0.,0.,7.8);
		float shop_v=9.;      // 这个像素在店面里的高度，hb_shop_v。只留这一个数往下传：多带两三个变量，整屏楼要多花近 1 毫秒
		if(v<fh*ceil(lift/fh+.75) && v>-.6){      // 店面那几层，再往上什么都不用算
			shop_row=vec4(fract(u/7.8),h21(vec2(floor(u/7.8),3.)+seed*5.),h21(vec2(floor(u/7.8),9.)+seed*3.),7.8);
			if(front_on>.5){
				int band_row=textureSize(bdata,0).y*3/4+f_id/256;
				vec4 edge_row=texelFetch(bdata,ivec2(f_id%256,band_row),0);
				hb_trade(shop_row,f_id,edge_row,p.xz,n.xz);
				if(lift>.05){lift=hb_sill(bdata,texelFetch(bdata,ivec2(f_id%256,row+2),0),edge_row,p.xz,n.xz);}
			}else{lift=0.;}
			shop_v=hb_shop_v(v,lift,fh);
		}
		float fi = floor(v / fh);
		float fv = fract(v / fh);
		// CU-01：裙楼、墙面贴图、玻璃色调（cu_on = 0 时什么都不改，见 shaders/city_up/cu_bldg.gdshaderinc）
		vec3 col0;
		vec4 gflat;
		int style0 = style;
		float bh = A.y - base;
		cu_pre(seed, bh, u, v, fi, style, col, col0, gflat, m_glass_flat);
		hb_skin(finish,col,seed,bh,style0,fi);
		float aau = fwidth(u);
		float aav = fwidth(v) / fh;
		// CL-01 贴图的求导：连续坐标上算，格子边上不出缝（店面一张 7.46 米 × 0.69 层高）
		vec2 d_u = vec2(dFdx(u), dFdy(u));
		vec2 d_v = vec2(dFdx(v), dFdy(v)) / fh;
		vec2 f_dx = vec2(d_u.x / (shop_row.w*.956), d_v.x / 0.69);
		vec2 f_dy = vec2(d_u.y / (shop_row.w*.956), d_v.y / 0.69);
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
		vec3 sky_glass = mix(gflat.rgb*0.8+vec3(0.25,0.22,0.16),gflat.rgb*0.92+vec3(0.18,0.15,0.10),above);
		sky_glass += vec3(0.145,0.169,0.195)*fres + 0.038*streak*above;
		refl = mix(refl, mix(sky_glass,gflat.rgb*0.76,smoothstep(0.02,0.19,m_lit_win)), gflat.a);
#ifndef CITY_FAR
		refl = hb_mirror(p,rr,refl,fres,smoothstep(.02,.38,m_lit_win),length(p-CAMERA_POSITION_WORLD));
		refl = hb_avenue(p,rr,refl,fres,smoothstep(.02,.38,m_lit_win),length(p-CAMERA_POSITION_WORLD));
#endif
		// 整栋楼每几层一段反光强弱不同（远看幕墙有一段段的深浅，不是一整块均匀的浅蓝）
		float zone = h21(vec2(floor(fi / mix(3.0, 7.0, h11(seed * 5.0))), seed * 9.0));
		// PF-52c：wf = 远处平均色的份量（0 = 原样细节）；CITY_FAR 变体恒为 1，下面整段细节编译期就去掉了
#ifdef CITY_FAR
		float wf = 1.0;
#else
		float wf = far_win.y != 0.0 ? smoothstep(far_win.x, far_win.y, length(VERTEX)) : 0.0;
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
			alb = mix(alb, mix(col, vec3(0.78, 0.80, 0.82), 0.6) * 0.95, span);
			metal = mix(metal, 0.3, span);
			rough = mix(rough, 0.3, span);
			alb = mix(alb, frame, mull);
			metal = mix(metal, 0.5, mull);
			rough = mix(rough, 0.35, mull);
			pane_k=(1.-mull)*(1.-span);
		} else if (style == 2) {
			// 横向带窗
			float bu = u / 1.8;
			float g = smoothstep(0.30 - aav, 0.30 + aav, fv) * (1.0 - smoothstep(0.88 - aav, 0.88 + aav, fv));
			float mull = band(fract(bu), 0.025, aau / 1.8);
			float hv = h21(vec2(floor(bu), fi) + seed * 17.0);
			alb = col * 0.985;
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
			alb = mix(alb, col * 0.86, mull * g);
			metal *= 1.0 - mull;
			pane_k=g*(1.-mull);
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
			alb = mix(alb, col * 0.84, slab * glz4);
			pane_k=glz4*(1.-slab);
		} else {
			// 实墙开窗（1）/ 小店铺（3）
			float bay = style == 3 ? 2.4 : mix(2.6, 3.6, h11(seed * 3.0));
			float bu = u / bay;
			float cu = fract(bu);
			float ww = style == 3 ? 0.42 : 0.55;
			float wx = smoothstep(0.5 - ww * 0.5 - aau / bay, 0.5 - ww * 0.5 + aau / bay, cu) * (1.0 - smoothstep(0.5 + ww * 0.5 - aau / bay, 0.5 + ww * 0.5 + aau / bay, cu));
			float wy = smoothstep(0.26 - aav, 0.26 + aav, fv) * (1.0 - smoothstep(0.82 - aav, 0.82 + aav, fv));
			float win = wx * wy;
			pane_k=win;
			float hv = h21(vec2(floor(bu), fi) + seed * 13.0);
			// 窗框：比窗大一圈
			float ww2 = ww + 0.06;
			float fx = smoothstep(0.5 - ww2 * 0.5 - aau / bay, 0.5 - ww2 * 0.5 + aau / bay, cu) * (1.0 - smoothstep(0.5 + ww2 * 0.5 - aau / bay, 0.5 + ww2 * 0.5 + aau / bay, cu));
			float fy = smoothstep(0.23 - aav, 0.23 + aav, fv) * (1.0 - smoothstep(0.85 - aav, 0.85 + aav, fv));
			float frame = fx * fy - win;
			vec3 wall = col * 0.985 * (1.0 - 0.06 * band(fv, 0.03, aav));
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
				alb = mix(wall, refl * 0.95, win);      // SCN-12：窗里先垫映天的颜色，原来垫的是墙色，窗和墙分不开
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
		if (shop_v >= 0.0 && shop_v < 1.0 && has_shop(style, seed)) {
			float sv = shop_v;
			float shop_w = shop_row.w;
			float su = shop_row.x;
			float hv = shop_row.y;
			float hv2 = shop_row.z;
			float pil = band(su, 0.022, aau / shop_w);
			float glz = smoothstep(0.05, 0.07, sv) * (1.0 - smoothstep(0.69, 0.71, sv)) * (1.0 - pil);
			float mull = band(fract(u / 2.6), 0.02, aau / 2.6) * glz;
			bool shutter = hv < 0.09;
			vec3 wall0 = alb;
			if (shutter) {
				float rib = band(fract(v * 6.0), 0.18, fwidth(v * 6.0));
				alb = mix(alb, vec3(0.68, 0.69, 0.70) * (1.0 - 0.2 * rib), glz);
				metal = mix(metal, 0.4, glz);
			pane_k=glz*(1.-mull);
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
				front_put(ft, gflat, step(0.02, m_lit_win), vec3(0.0), m_win_glow * 0.81, front_glow, sk, alb, emit);
				float visor=smoothstep(.29,.89,ft.a)*sk;
				float film_k=(.091+.246*fres)*visor;
				alb=mix(alb,refl,film_k);
				rough=mix(rough,.243,visor);
				pane_k=max(pane_k,visor*.839);
				alb *= 1.0 - 0.28 * sk * smoothstep(0.655, 0.70, sv);          // 雨棚压下来的影子
				mull = 0.0;
			}
			alb = mix(alb, vec3(0.20, 0.21, 0.22), mull);
			// 柱子：外墙本色
			alb = mix(alb, wall0 * 0.9, pil * step(sv, 0.71));
			metal = mix(metal, 0.0, pil);
			// 雨棚 / 招牌下沿的阴影
			float sof = smoothstep(0.70, 0.71, sv) * (1.0 - smoothstep(0.77, 0.78, sv));
			alb = mix(alb, mix(col, vec3(0.52, 0.58, 0.70), 0.45), sof);
			metal = mix(metal, 0.0, sof);
			rough = mix(rough, 0.9, sof);
			// 按店种选招牌，在缩小级仍与店面一一对应。
			float sb = smoothstep(0.775, 0.785, sv) * (1.0 - smoothstep(0.975, 0.985, sv));
			if (sb > 0.0) {
				int k = shop_sign(shop_row.y, hv2);
				float sx = clamp((su - 0.03) / 0.94, 0.0, 1.0);
				float sy = clamp((sv - 0.78) / 0.20, 0.0, 1.0);
				vec2 suv = vec2((float(k % 4) + 1.0 - sx) / 4.0, (float(k / 4) + 1.0 - sy) / 32.0);
				vec3 sc = front_on>.5 ? hb_letter(k,sx,sy,f_dx,f_dy) : texture(signs,suv).rgb;
				// 招牌两端留一点边（灰色金属框）
				float edge = 1.0 - step(0.03, su) * step(su, 0.97);
				sc = mix(sc, vec3(0.55, 0.56, 0.58), edge);
				alb = mix(alb, sc, sb);
				emit += pow(sc, vec3(2.2)) * m_sign_glow * sb * (1.0 - edge);
				rough = mix(rough, 0.4, sb);
				metal = mix(metal, 0.0, sb);
				pane_k*=1.-sb;
			}
		}
		if ((shop_v < 0.0 || (shop_v > 1.5 && shop_v < 3.0)) && has_shop(style, seed)) {
			// 店面底下是石头墙脚，招牌以上到下一层楼板是实墙：被店面切掉半截的窗不画
			alb = shop_v < 0.0 ? mix(col, vec3(0.78, 0.77, 0.75), 0.55) * mix(0.90, 1.04, smoothstep(-1.13, -1.10, shop_v)) : col * 0.97;
			emit = vec3(0.0);
			metal = 0.0;
			rough = 0.85;
			pane_k = 0.0;
		}
		alb *= mix(m_grad_lo, m_grad_hi, smoothstep(0.0, m_grad_h, v));
		if (v < -0.2) {
			alb = col * 0.88;
			metal = 0.0;
			rough = 0.9;
			emit = vec3(0.0);
		}
		// 先给新版近景墙面叠加街区细节，再混合远窗，避免远处继续采样近景材质。
		cu_post(seed, bh, style0, col0, n, u, v, fi, fh, alb, emit);
		if(hb_stock) {
			if(cu_mech(style0,bh,fi,seed)>.5 || v>bh-2.1) {
				hb_dress(finish,alb,38,2.2,.073,.91);
				pane_k=0.;
			}
			finish.bump*=1.-pane_k;
			emit+=pow(clamp(refl,vec3(0.),vec3(1.)),vec3(2.2))*(.029+.059*fres)*pane_k*(1.-smoothstep(.12,.49,m_lit_win));
		}
		hb_wall(alb,emit,p,n,v,smoothstep(.02,.38,m_lit_win));
		}	// wf < 1.0
		if (wf > 0.0) {
			vec3 fa;
			vec3 fe;
			far_wall(shop_row, shop_v, style, col, refl, glass_t, seed, zone, fres, fv, fi, v, u, fh, aav, f_dx, f_dy, fa, fe);
			alb = mix(alb, fa, wf);
			emit = mix(emit, fe, wf);
		}
	} else if (f_kind == 0 || f_kind == 1) {
		// ---------- 屋顶 ----------
		float g = h11(seed * 19.0);
		vec3 rc = g < 0.35 ? vec3(0.50, 0.58, 0.54) : (g < 0.7 ? vec3(0.66, 0.66, 0.64) : vec3(0.58, 0.56, 0.55));
		rc = mix(rc, g < 0.30 ? vec3(0.79, 0.86, 0.82) : (g < 0.62 ? vec3(0.87, 0.88, 0.89) : (g < 0.84 ? vec3(0.90, 0.85, 0.78) : vec3(0.81, 0.85, 0.88))), m_fresh);
		rc = mix(rc, col, 0.15);
		rc = cu_roof(rc, seed, p.xz);
		int cap=g<.33 ? 61 : (g<.66?53 : (g<.88?3:38));
		hb_dress(finish,rc,cap,cap==38?4.4:5.5,.42,.99);
		alb = rc;      // SCN-12：1.2 米的小方格和噪点去掉，分格缝只留 hb_roof、hb_membrane 两道淡的
		hb_roof(alb,p);
		hb_membrane(alb,seed,p.xz);
		rough = 0.92;
	} else if (f_kind == 2) {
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
		alb = vec3(0.68, 0.67, 0.65) * (0.82 + 0.26 * nz);
		alb = mix(alb, vec3(0.52, 0.38, 0.30), step(0.86, vnoise(p.xy * 9.0 + p.z * 5.0)) * 0.35);
		rough = 1.0;
	}
	if(f_kind>=2) {
		int lining=f_kind==2 ? (n.y>.5 ? 20 : (n.y<-.5?54:7)) : 3;
		hb_dress(finish,alb,lining,2.48,.43,.88);
	}
	NORMAL=hb_polish(NORMAL,finish);
	ALBEDO = srgb_in ? pow(max(alb, vec3(0.0)), vec3(2.2)) : alb;
	// 光照是 cel_light 自己算的：引擎的高光 / 金属反射都关掉（粗糙度 1 也是「场景」的记号：描边按场景线画）
	ROUGHNESS = mix(min(finish.grit,rough),.187,clamp(pane_k,.0,1.));
	METALLIC = max(finish.alloy*.3,metal*.29)+.05*pane_k;
	SPECULAR = .047+.41*clamp(pane_k,0.,1.);
	EMISSION = emit;
	HB_CAP
}
