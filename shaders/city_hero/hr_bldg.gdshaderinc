// HR 涩谷十字路口精品楼（scripts/city_hero/hr_build.gd，_tasks/city_hero/DESIGN.md §2~§5）的正文。两份外壳：
//   hr_bldg.gdshader     平时
//   hr_bldg_dk.gdshader  #define DK_HIDE：挨过打以后换上（换成 DK 体素画的 8 米块、塌掉的部分丢掉，同 city_bldg_dk）
// 顶点：世界坐标（网格挂原点），UV = 贴图坐标，UV2 = (楼号, 层号)，COLOR = (染色 rgb, a = 烘的环境遮蔽)。
// 0..15 金属、幕墙和屋顶。100..105 沿用三页招牌的 UV，偶数层背光。
//   16~23 = 店面室内贴图数组 shop_tex 第 0~7 层（按店种分：咖啡 / 服装 / 便利店 / 药妆 / 餐馆 / 数码 / 书店 / 甜品），当第 10 层（店面）处理。
// 光照和城里的楼同一套（cel_light 两段式 + CEL_BAND），颜色按 sRGB 原值算、最后 srgb_in 统一转（兼容渲染器 / 网页当 sRGB，不转）。
// 夜里亮窗、招牌、店面的参数和城里同名（m_lit_win / m_win_a / m_win_b / m_win_glow / m_sign_glow / shop_glow …），hr_build 每 0.5 秒从 world.mat_bldg 抄。
// 电脑玻璃反射（只在 Forward+）：玻璃像素降粗糙度、给一点高光，引擎的反射探针（hr_build 放的，只照精品楼）加上去；手机 / 网页不走这段。
// 粗糙度 1 = 「场景」的描边记号（cel_ink：< 0.1 才是角色），玻璃最低 0.2 左右，不会被当角色描线。
render_mode depth_draw_opaque, cull_back;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define CEL_BAND
#define HB_REACH
#include "res://shaders/city/hb_center.gdshaderinc"
#include "res://shaders/city/hb_projection.gdshaderinc"
#include "res://shaders/city/hb_echo.gdshaderinc"
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
#ifdef DK_HIDE
#include "res://shaders/destruct_kit/dk_hide.gdshaderinc"
#endif
#ifdef HB_LITE
#include "res://shaders/destruct_kit/dk_split.gdshaderinc"
#endif

uniform sampler2D bdata : filter_nearest;      // 城里的楼表（city_world_scene._bdata_row）：底 / 顶、能不能拆；精品楼沿用原楼号
uniform sampler2DArray hr_trim : filter_linear_mipmap_anisotropic, repeat_enable;   // 立面贴图数组（手写颜色按 sRGB 原值取）
uniform sampler2DArray neon : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float trim_on = 0.;
uniform float sign_on = 0.;
uniform bool srgb_in = true;
uniform float refl_k = 0.0;                    // 电脑玻璃反射强度（0 = 关）；hr_build 只在电脑档 Forward+ 设
uniform float glass_rough = 0.24;              // 玻璃粗糙度：别低于 0.1（描边记号）
uniform float glass_spec = 0.42;               // 玻璃高光（引擎 F0 = 0.16 × spec²，正对很弱、斜看才显）
// 下面这组和 city_bldg 同名，由 hr_build 从 world.mat_bldg 抄过来（默认值 = 白天）
uniform float m_lit_win = 0.0;
uniform vec3 m_win_a = vec3(1.0, 0.78, 0.46);
uniform vec3 m_win_b = vec3(0.82, 0.92, 1.0);
uniform float m_win_glow = 1.0;
uniform vec4 m_glass_flat = vec4(0.62, 0.70, 0.86, 0.0);
uniform vec3 m_grad_lo = vec3(1.0);
uniform vec3 m_grad_hi = vec3(1.0);
uniform float m_grad_h = 70.0;
uniform float m_sign_glow = 0.28;
uniform float shop_glow = 0.9;
// 与城市共用 12 种双跨橱窗。网格 16..23 仍按原店种选择，10 为独立窗。
uniform sampler2DArray shop_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool shop_on = false;
// 第三轮「明亮干净」：玻璃白天的底色 = 城里的玻璃色（m_glass_flat，220 米外老楼同一块色，不断层），
// 上面画一层很淡的天光：楼越高越亮（映天）、斜着看更亮（像 Fresnel）、少数楼一两道很宽很淡的斜光带；两档渲染器都走（不是真反射，电脑的探针反射另外叠）。
// glass_paint = 0 关掉画的天光（只剩平涂玻璃色 + 室内），出问题时 hr_build / 材质上直接调
uniform float glass_paint = 1.0;
uniform float glass_see = 0.34;                // 正对着看透进去看到室内（贴图里的天花灯、隔断）的份量
uniform float frame_lift = 0.50;
// 星灯街的四宫格图集。各留 6px 隔离带。
uniform sampler2D walk_shop : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D walk_sign : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D walk_poster : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool walk_on = false;
vec2 walk_tile(int tile, vec2 uv) {
	return vec2(float(tile % 2), float(tile / 2)) * 0.5 + 0.006 + clamp(uv, vec2(0.0), vec2(1.0)) * 0.488;
}

varying flat int v_id;
varying flat int v_layer;
varying vec3 v_wp;

void vertex() {
	v_id = int(UV2.x + 0.5);
	v_layer = int(UV2.y + 0.5);
	v_wp = VERTEX;
#ifdef DK_HIDE
	// 网格挂原点不转不缩：模型坐标 = 世界坐标；不能拆的楼（楼表第三格 y = 0）传 0，同 city_bldg.gdshaderinc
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
	// PF-182：带 discard 的着色器在手机显卡上写不了提前深度，被前面楼挡住的墙也得整片算一遍，骁龙 870 一帧白花 3 毫秒。
	// 精简档分两遍画：HB_SOLID 画实墙和玻璃，没有 discard；HB_CUT 只画要镂空的栏杆和招牌。投影照旧由实墙那遍一起投。
#if defined(HB_SOLID) || defined(HB_CUT)
	bool holed = v_layer == 15 || (v_layer >= 100 && v_layer <= 105);
#ifdef HB_SOLID
	if (holed && !IN_SHADOW_PASS) {
#else
	if (!holed || IN_SHADOW_PASS) {
#endif
		VERTEX = vec3(0.0);
	}
#endif
}

float hr_h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float hr_band(float x, float a, float b, float aa) { return smoothstep(a - aa, a + aa, x) * (1.0 - smoothstep(b - aa, b + aa, x)); }

// 贴图没载到时的纯色兜底：每层一个底色，窗类层画个简单的框 + 玻璃（A = 玻璃）
vec4 hr_flat(int L, vec2 uv, vec2 aa) {
	vec2 f = vec2(fract(uv.x), 1.0 - fract(uv.y));      // 烘焙 v 按图片方向（往下增），这里翻成 f.y = 层里往上，下面的框 / 实板 / 扶手才在对的位置
	if (L == 0) { return vec4(0.74, 0.74, 0.72, 1.0); }
	if (L == 1) { return vec4(0.88, 0.86, 0.80, 1.0); }
	if (L == 2) { return vec4(0.36, 0.38, 0.41, 1.0); }
	if (L == 3) { return vec4(0.74, 0.76, 0.79, 1.0); }
	if (L == 4) { return vec4(0.92, 0.92, 0.90, 1.0); }
	if (L == 5) { return vec4(0.80, 0.72, 0.60, 1.0); }
	if (L >= 6 && L <= 10) {
		vec4 r = L == 6 ? vec4(0.05, 0.95, 0.17, 0.98) : (L == 7 ? vec4(0.02, 0.98, 0.30, 0.86) : (L == 8 ? vec4(0.25, 0.75, 0.25, 0.85)
			: (L == 9 ? vec4(0.10, 0.90, 0.05, 0.90) : vec4(0.04, 0.96, 0.04, 0.84))));
		float g = hr_band(f.x, r.x, r.y, aa.x) * hr_band(f.y, r.z, r.w, aa.y);
		vec3 wall = L == 6 ? vec3(0.78, 0.80, 0.82) : (L == 8 ? vec3(0.88, 0.86, 0.80) : vec3(0.80, 0.80, 0.79));
		return vec4(mix(wall, vec3(0.42, 0.52, 0.62) * mix(0.85, 1.1, f.y), g), g);
	}
	if (L == 11) { return vec4(vec3(0.55, 0.56, 0.57) * (0.8 + 0.2 * step(0.5, fract(uv.y * 8.0))), 1.0); }
	if (L == 12) { return vec4(0.62, 0.63, 0.62, 1.0); }
	if (L == 13) { return vec4(0.76, 0.77, 0.77, 1.0); }
	if (L == 14) {
		float k = floor(clamp(uv.y, 0.0, 0.9999) * 16.0);
		return k >= 13.5 ? vec4(0.95, 0.95, 1.0, 1.0) : vec4(0.80, 0.80, 0.80, 1.0);
	}
	// 15 栏杆：竖杆 + 扶手 + 下半磨砂板
	float bar = max(step(f.x, 0.06), step(0.88, f.y));
	float pan = step(f.y, 0.55) * 0.7;
	return vec4(mix(vec3(0.82, 0.86, 0.88), vec3(0.30, 0.32, 0.34), bar), max(bar, pan));
}

// 夜里这一格窗亮多少（照 city_front.win_lamp：五分之一的楼层在加班；一格不到两三个像素时换成四格一段，再远取平均，不闪）
// cell = (第几跨, 第几层)，cpp = 一个像素盖几格
float hr_lamp(vec2 cell, float bid, float amount, float cpp, out float lh) {
	lh = hr_h3(vec3(cell, bid * 0.731));
	if (amount < 0.001) {
		return 0.0;
	}
	float a = amount * mix(0.55, 2.4, step(0.80, hr_h3(vec3(7.0, cell.y, bid * 0.731 + 0.37))));
	float b = fract(lh * 373.7);
	float near = step(lh, a) * mix(0.22, 1.0, b * b);
	float lm = hr_h3(vec3(floor(cell.x / 4.0), cell.y, bid * 0.731 + 0.11));
	float mid = step(lm, a) * 0.75;
	float k1 = smoothstep(0.30, 0.75, cpp);
	float k2 = smoothstep(0.35, 1.0, cpp * 0.25);
	return mix(mix(near, mid, k1), amount * 0.40, k2);
}

// 保持三页原 UV，直排灯箱在图集中逆时针转过 90°。每个切片有独立的 mip 链。
vec4 hb_print(int page, vec2 uv, vec2 dx, vec2 dy) {
	bool turned = page == 2 ? (uv.y < .25 || (uv.y < .5 && uv.x < .5)) : (uv.x < .5 && uv.y > .75);
	bool directory = uv.x >= .5 && (page == 2 ? (uv.y >= .5 && uv.y < .75) : (uv.y >= .75 && uv.y < .875));
	bool sticker = page == 2 ? uv.y >= .75 : (uv.y > .875 && uv.x > .5);
	bool poster = page < 2 && uv.y >= .5 && uv.y < .75;
	if (turned) {
		vec2 st = uv * 4.;
		uv = (floor(st) + vec2(fract(st.y), 1.-fract(st.x))) * .25;
		dx = vec2(dx.y, -dx.x);
		dy = vec2(dy.y, -dy.x);
	}
	vec2 tiles = vec2(4.,8.);
	vec2 z = uv * tiles;
	vec2 a = floor(z);
	vec2 cells = directory ? vec2(2.,8.) : (sticker ? vec2(4.,2.) : (poster ? vec2(1.) : vec2(1.,2.)));
	vec2 p = fract(z) * cells;
	vec2 du = dx * tiles;
	vec2 dv = dy * tiles;
	// 缩小时把采样中心收进本格，尤其是八层楼名条和横跨街道的竖牌。
	vec2 pad = min(vec2(.465), (vec2(.0011,.0021) + .66 * (abs(du)+abs(dv))) * cells);
	vec2 loc = (floor(p) + clamp(fract(p),pad,1.-pad)) / cells;
	return textureGrad(neon, vec3(loc,32.*float(page)+a.y*4.+a.x),du,dv);
}

// ---- 远处幕墙竖框（第三轮 WEB 代理加，独立函数；LOOK 改玻璃时不用动它）----
// 网页 / 手机只有 l 档（没有竖框、楼层线真几何），幕墙 / 带形窗（层 6、7）贴图里的竖框只有一两像素宽，一跨缩到十几像素以下时
// mip 把它平均没了，只剩层间板的横线 → 远看一道道横条纹。这里在跨的分界（fract(u) = 0）补一条按像素盒式滤波的竖框
// （解析积分，不闪、不出摩尔纹），近处（一跨 > 约 45 像素）完全不起作用，照贴图自己的框。框色浅银、不透明（A 降 → 不当玻璃）。
// 电脑 d 档同样生效（真竖框正好在跨分界上，远处两者重合）。hr_far_mullion_k = 0 关掉。
uniform float hr_far_mullion_k = 1.0;
float hr_pulse_int(float x, float w) {
	float y = x + w * 0.5;
	return floor(y) * w + min(fract(y), w);
}
vec4 hr_far_mullion(vec4 t, vec2 uv, vec2 aa, bool full) {
	float fw = max(aa.x, 1e-4);
	float k = smoothstep(0.022, 0.09, fw) * hr_far_mullion_k;     // 一跨 < 约 45 → 11 像素时淡入
	if (k < 0.001) {
		return t;
	}
	float w = 0.075;                                               // 竖框宽：一跨的 7.5%（2.7 米跨 ≈ 0.2 米，同 d 档竖框条）
	float cov = (hr_pulse_int(uv.x + fw * 0.5, w) - hr_pulse_int(uv.x - fw * 0.5, w)) / fw;
	cov = clamp(cov, 0.0, 1.0) * k * (full ? 1.0 : smoothstep(0.15, 0.6, t.a));     // 带形窗（full = false）只在玻璃带里画
	vec3 mull = vec3(0.80, 0.82, 0.85);
	return vec4(mix(t.rgb, mull, cov), t.a * (1.0 - cov));
}

void fragment() {
#ifdef DK_HIDE
	if (DK_HIDE_DISCARD) {
		discard;
	}
#endif
	HbFace finish=hb_face(v_wp,NORMAL,mat3(INV_VIEW_MATRIX),length(VERTEX));
	int L = v_layer;
	float bid = float(v_id);
	vec3 frame_n=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	hb_solar_cut=0.;
	if(dot(frame_n,hb_beam.xyz)>.015 && L<13) {
		hb_solar_cut=hb_street_beam(v_wp.xz+frame_n.xz*2.4,v_wp.y,-VERTEX.z);
	}
	vec3 tint = COLOR.rgb;
	float ao = COLOR.a;
	// 求导放在分支外面（各层分支里再取样，不在发散的控制流里求导）
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec2 aa = fwidth(UV) + 0.001;
	vec4 B0 = texelFetch(bdata, ivec2(v_id % 256, (v_id / 256) * 3), 0);
	float base = B0.x;
	float top = max(B0.y, base + 4.0);
	float nightk = clamp(m_lit_win / 0.22, 0.0, 1.0);

	vec3 alb = tint;
	vec3 emit = vec3(0.0);
	float gm = 0.0;          // 玻璃份量（反射用）
	float lit = 0.0;         // 亮着灯的份量（亮窗不反射）
	if (L < 24) {
		// 同类店面成对拼合成完整橱窗，最右边可自然循环。
		int kind = L - 16;
		bool shop_x = L >= 16;
		vec4 t;
		if (shop_x && shop_on) {
			int style = kind == 0 ? 1 : (kind == 1 ? 7 : (kind == 2 ? 0 : (kind == 3 ? 10 : (kind == 4 ? 2 : (kind == 5 ? 5 : (kind == 6 ? 6 : 3))))));
			vec2 cover = vec2(.5,1.);
			t = textureGrad(shop_tex,vec3(UV*cover, float(style)),dx*cover,dy*cover);
		} else {
			int Lt = shop_x ? 10 : L;
			t = trim_on > 0.5 ? textureGrad(hr_trim, vec3(UV, float(Lt)), dx, dy) : hr_flat(Lt, UV, aa);
		}
		if (shop_x) {
			L = 10;
		}
		if (L == 6 || L == 7) {
			t = hr_far_mullion(t, UV, aa, L == 6);     // 远处补竖框（上面独立函数，WEB 代理）
		}
		alb = t.rgb * tint;
		if (L >= 6 && L <= 9) {
			// 框 / 层间板 / 窗间墙：深的部分往银灰提（浅的墙几乎不动）
			float fl = dot(t.rgb, vec3(0.30, 0.59, 0.11));
			vec3 lifted = vec3(1.0) - (vec3(1.0) - t.rgb) * 0.55;
			alb = mix(t.rgb, lifted, frame_lift * smoothstep(0.80, 0.40, fl)) * tint;
		}
		if (L >= 6 && L <= 10) {
			// ---------- 玻璃：每栋楼一个色调（天蓝 / 浅蓝 / 淡灰蓝），每格深浅差一点，跟着时辰走，夜里亮窗 ----------
			gm = clamp(t.a, 0.0, 1.0);
			vec2 cell = floor(UV);
			float hb = hr_h3(vec3(bid, 3.1, 7.7));
			vec3 gt = hb < 0.40 ? vec3(0.90, 0.95, 1.04) : (hb < 0.70 ? vec3(0.88, 0.97, 1.03) : vec3(0.97, 0.97, 1.00));
			float hc = hr_h3(vec3(cell, bid + 0.5));
			float hf = clamp((v_wp.y - base) / (top - base), 0.0, 1.0);
			// 白天：城里的玻璃色打底（m_glass_flat；没给就用默认浅蓝灰）+ 画的天光 + 透进去一点室内
			vec3 gfl = mix(vec3(0.62, 0.74, 0.90), m_glass_flat.rgb, m_glass_flat.a);
			float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
			vec3 g_hi = mix(gfl, vec3(0.92, 0.96, 1.0) * max(max(gfl.r, gfl.g), gfl.b) / 0.92, 0.55);   // 映天：浅、偏白
			vec3 g_lo = gfl * vec3(0.74, 0.84, 0.92);
			float vg = clamp(hf * 0.85 + fres * 0.55 + (hc - 0.5) * 0.10, 0.0, 1.0);
			vec3 refl = mix(gfl, mix(g_lo, g_hi, smoothstep(0.05, 0.95, vg)), glass_paint);
			// 一两道很宽很淡的斜光带（六成楼有；沿墙水平米数 + 高度 45° 斜着走）
			vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
			vec3 look = normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
			refl = hb_mirror(v_wp,reflect(-look,wn),refl,fres,smoothstep(.02,.38,m_lit_win),length(v_wp-CAMERA_POSITION_WORLD));
			if (gm>.06) {
				refl=hb_avenue(v_wp,reflect(-look,wn),refl,fres,smoothstep(.02,.38,m_lit_win),length(v_wp-CAMERA_POSITION_WORLD));
			}
			float along = dot(v_wp.xz, normalize(vec2(-wn.z, wn.x) + vec2(1e-4)));
			float dg = (along + v_wp.y) / 38.0 + hr_h3(vec3(bid, 1.7, 4.1)) * 7.0;
			float fd = fract(dg);
			float streak = smoothstep(0.10, 0.0, abs(fd - 0.30)) + 0.6 * smoothstep(0.035, 0.0, abs(fd - 0.47));
			refl = mix(refl, g_hi * 1.05, clamp(streak, 0.0, 1.0) * 0.22 * glass_paint * step(0.4, hr_h3(vec3(bid, 8.2, 0.6))));
			// 同一层窗的遮光帘保持连续，远处淡出细节。
			float row = hr_h3(vec3(bid, cell.y, 3.8));
			float blind = 1.0 - smoothstep(0.28, 0.31, fract(UV.y) + 0.20 * hc);
			float soffit = smoothstep(0.04, 0.16, fract(UV.y));
			float nearby = 1.0 - smoothstep(0.06, 0.26, aa.y);
			refl *= 1.0 - nearby * ((1.0 - soffit) * 0.16 + 0.12 * blind * step(0.52, row));
			refl *= mix(0.93, 1.03, row);
			// Deep spandrel, a thin lit aluminium sill and blinds behind the pane.
			float blinds = step(0.59,row)*step(hc,0.70)*nearby;
			float slats = 1.0-smoothstep(0.12,0.44,abs(fract(UV.y*17.0)-0.5));
			float sunshade = (1.0-smoothstep(0.12,0.16,fract(UV.y))) * nearby;
			// SCN-12：白天的玻璃是干净的天蓝，夜里压回原来的深浅。
			refl *= mix(vec3(0.85,0.89,0.93),vec3(0.68,0.735,0.785),nightk)*(1.0-0.12*sunshade);
			refl = mix(refl,vec3(0.80,0.87,0.93)*(0.82+slats*0.18)*(1.0-0.35*nightk),0.35*blinds*(1.0-smoothstep(0.04,0.08,aa.y)));
			refl += vec3(0.09,0.108,0.132)*fres;
			float see = glass_see * (1.0 - fres) * (L==10 ? 1.0 : .87);
			vec3 tn = tint * gt / max(max(tint.r, tint.g), max(tint.b, 0.05));
			vec3 day = mix(refl, clamp(t.rgb * 1.22, vec3(0.0), vec3(1.0)), see) * mix(vec3(1.0), tn, 0.35) * mix(0.95, 1.04, hc);
			float lh;
			float on;
			vec3 room;
			float lum = dot(t.rgb, vec3(0.30, 0.59, 0.11));
			if (L == 10) {
				// 店面：橱窗里的东西照旧，夜里亮、白天也有一点
				on = 1.0;
				room = t.rgb * vec3(1.0, 0.93, 0.82);
				lh = 0.0;
			} else {
				on = hr_lamp(cell, bid, m_lit_win, max(aa.x, aa.y), lh);
				vec3 lamp = fract(lh * 91.3) < 0.62 ? m_win_a : m_win_b;
				// 贴图里的玻璃偏暗（白天的天光色），夜里按灯色提亮：屋里的东西还看得出、整格是一块暖 / 冷的光
				// 烘焙 UV 按图片方向（kit.py V_IMG：一层里 fract(v) = 0 在层顶），所以 1 - fract(v) 才是「层里往上」：上亮（天花灯）下暗
				room = mix(lamp * (0.62 + 0.38 * lum), clamp(t.rgb * 1.5, vec3(0.0), vec3(1.0)) * lamp, 0.35) * mix(0.40, 1.0, smoothstep(0.05, 0.95, 1.0 - fract(UV.y)));
			}
			float o = on * gm;
			if (L == 10) {
				// 店面白天以室内为主（货架 / 桌椅 / 灯看得清），只蒙一层淡淡的玻璃色
				// 精品街区保留玻璃掩码和窗框，按店种和楼号选择内装。
				vec3 interior = t.rgb * tint;
				int tile = kind == 2 ? 2 : (kind == 4 ? 0 : (kind == 7 ? 3 : -1));
				if (walk_on && tile >= 0 && hb < 0.73) {
					room = textureGrad(walk_shop, walk_tile(tile, fract(UV)), dx * 0.488, dy * 0.488).rgb;
					interior = room * vec3(0.94, 0.96, 1.0);
				}
				vec3 day_s = mix(interior, refl, 0.10 + 0.31 * fres);
				alb = mix(alb, mix(day_s, room, 0.6 * nightk), gm);
				emit += pow(room, vec3(2.2)) * shop_glow * mix(0.29, 0.76, nightk) * gm;
				lit = gm * nightk;
			} else {
				alb = mix(alb, mix(day, room, 0.85 * o), gm);
				emit += pow(room, vec3(2.2)) * m_win_glow * o;
				lit = o;
			}
		} else if (L == 15) {
#ifndef PC_SOLID
			if (t.a < 0.5) {
				discard;
			}
#endif
		} else if (L == 11 || L == 12) {
			// 百叶 / 格栅、屋面贴图偏深：往浅灰提一点（设备层不要一条黑带；从天上看屋顶不发灰发暗，接得上 220 米外老楼的浅屋顶）
			alb = mix(alb, (vec3(1.0) - (vec3(1.0) - t.rgb) * 0.62) * tint, frame_lift);
		} else if (L == 14) {
			// 收边条：14 霓虹灯管、15 跑马灯点阵带 A = 发光
			float k = floor(clamp(fract(UV.y), 0.0, 0.9999) * 16.0);
			if (k > 13.5) {
				emit += pow(alb, vec3(2.2)) * t.a * mix(0.35, 1.5, nightk);
			}
		}
		// 外墙从楼脚到高处一道渐变（同城里的楼，按氛围）
		alb *= mix(m_grad_lo, m_grad_hi, smoothstep(0.0, m_grad_h, v_wp.y - base));
	} else if (L >= 100 && L <= 105) {
		// ---------- 招牌图集：100 / 101 第一页，102 / 103 第二页，104 / 105 第三页；A < 0.5 丢（异形招牌、镂空字）----------
		vec4 s = vec4(0.92, 0.90, 0.86, 1.0);
		if (sign_on > .5) {
			s = hb_print((L-100)/2,UV,dx,dy);
		}
#ifndef PC_SOLID
		if (s.a < 0.5) {
			discard;
		}
#endif
		alb = s.rgb * tint;
		if (L == 100 || L == 102 || L == 104) {
			// 按图集分区给夜里亮度：wide / strip / blade 灯箱最亮，big 中等，sq 弱（DESIGN §3 版式）；
			// 第三页：v < 0.75（竖招牌 / 横招牌 / 灯箱条）1.0，sq 上两排（伸出方灯箱）0.9，下两排（贴纸 / 海报）0.4
			vec2 u = UV;
			float ck = u.y < 0.5 ? 1.0 : (u.y < 0.75 ? 0.7 : (u.x < 0.5 ? 1.0 : (u.y < 0.875 ? 1.0 : 0.45)));
			if (L == 104) {
				ck = u.y < 0.75 ? 1.0 : (u.y < 0.875 ? 0.9 : 0.4);
			}
			emit += pow(alb, vec3(2.2)) * m_sign_glow * ck * mix(0.6, 1.25, nightk);
		}
	} else if (L >= 106 && L <= 115 && walk_on) {
		if (L <= 109) {
			float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			vec3 art = textureGrad(walk_shop, walk_tile(L - 106, UV), dx * 0.488, dy * 0.488).rgb;
			float rim = smoothstep(0.0, 0.09, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
			float window_k = L == 106 ? 0.04 : 0.24;
			alb = mix(art * 0.90, m_glass_flat.rgb, f * f * window_k);
			float hot = smoothstep(0.64, 1.0, max(art.r, max(art.g, art.b)));
			emit = pow(art, vec3(2.2)) * mix(srgb_in ? 0.58 : 0.76, 0.84, nightk) * (0.80 + 0.20 * rim + hot * hot * 0.28);
			gm = window_k * 0.62;
		} else if (L <= 111) {
			alb = textureGrad(walk_sign, UV, dx, dy).rgb * tint;
			if (L == 110) {
				emit = pow(alb, vec3(2.2)) * mix(srgb_in ? 0.28 : 0.46, 0.91, nightk);
			}
		} else {
			alb = textureGrad(walk_poster, walk_tile(L - 112, UV), dx * 0.488, dy * 0.488).rgb * tint;
			emit = pow(alb, vec3(2.2)) * mix(0.19, 0.72, nightk);
		}
	} else if (L == 201) {
		alb = tint;
		emit += pow(tint, vec3(2.2)) * mix(0.45, 1.6, nightk);
	}
	if(L<6) {
		int k=L==0 ? 4 : (L==1 ? 6 : (L==2 ? 38 : (L==3 ? 54 : (L==4 ? 52 : 14))));
		if(L==1 && mod(bid,3.)<=1.) { k=5; }
		if(L==0 && mod(bid,2.)<1.) { k=10; }
		if(L==4 && mod(bid,4.)<1.) { k=9; }
		hb_dress(finish,alb,k,hb_course(k),L==1?.79:.52,.98);
	} else if(L<=10 || (16<=L && L<24)) {
		int k=L==8 ? 46 : (L==9 ? 54 : (L==7 ? 50:11));
		hb_dress(finish,alb,k,hb_course(k),L==8?.42:.052,(1.-gm)*(L>=10?.31:.74));
	} else if(L==11 || L==12 || L==13 || L==14 || L==200) {
		int k=L==11?40:(L==12?3:(L==13||L==14?54:hb_enamel(tint)));
		hb_dress(finish,alb,k,L==12?4.91:1.4,L==12?.6:.045,.82);
		if(L==14 || L==200) {
			// SCN-12：近黑的收边、立柱和招牌背板提到蓝灰，白的和彩色的不动。
			float dim=1.-smoothstep(.14,.50,max(alb.r,max(alb.g,alb.b)));
			alb=mix(alb,alb*.5+vec3(.24,.28,.35),dim);
		}
	}
	// The detailed and compact roof use the same waterproofing, service joints
	// and occlusion below the equipment, anchored in the original deck.
	if(L==12 && frame_n.y>.89) {
		float family=fract(bid*.61803399+.205);
		if(v_wp.y<top+.7) {
			hb_roof(alb,v_wp);
			hb_membrane(alb,family,v_wp.xz);
			if(hb_center_on>.5) {
				// The HR contact field includes the exact rooftop footprint of the
				// housings and fans. Keep a short penumbra opposite the sun.
				vec2 along=hb_beam.xz/max(.64,hb_beam.y);
				float feet=hb_at(v_wp.xz+along*1.83).g;
				alb*=vec3(1.)-vec3(.30,.26,.18)*feet*hb_strength;
			}
		} else {
			alb*=vec3(.96,.98,1.);
		}
	} else if(L==200 && v_wp.y>top+.3 && abs(frame_n.y)<.17 && max(tint.r,tint.b)<.46) {
		// Folded galvanized backing of a sign and its service access rails.
		vec2 sheet=vec2(dot(v_wp.xz,vec2(-frame_n.z,frame_n.x))*.629,v_wp.y*.712);
		vec2 span=max(fwidth(sheet),vec2(.001));
		vec2 seam=1.-smoothstep(vec2(.031),vec2(.057)+.51*span,abs(fract(sheet)-.5));
		float bar=max(seam.x,seam.y)*(1.-smoothstep(.23,.655,max(span.x,span.y)));
		alb+=bar*vec3(.122,.148,.156);
		ao=max(ao,.82);
	}
	NORMAL=hb_polish(NORMAL,finish);
	alb *= mix(vec3(.30,.36,.48),vec3(1.),ao);
	ALBEDO = srgb_in ? pow(max(alb, vec3(0.0)), vec3(2.2)) : alb;
	EMISSION = emit;
	ROUGHNESS=mix(finish.grit,.185,gm);
	METALLIC=finish.alloy*.34+gm*.05;
	SPECULAR = 0.0;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// 电脑档玻璃：反射探针的高光只落在玻璃上，亮着灯的窗不反
	float g = gm * refl_k * (1.0 - 0.8 * lit);
	if (g > 0.002) {
		ROUGHNESS = mix(ROUGHNESS, glass_rough, min(g, 1.0));      // 夹住：粗糙度掉到 0.1 以下会被描边当成角色
		SPECULAR = min(glass_spec * g, 1.0);
	}
#endif
	HB_CAP
}
