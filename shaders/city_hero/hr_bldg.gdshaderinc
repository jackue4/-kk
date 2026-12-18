// HR 涩谷十字路口精品楼（scripts/city_hero/hr_build.gd，_tasks/city_hero/DESIGN.md §2~§5）的正文。两份外壳：
//   hr_bldg.gdshader     平时
//   hr_bldg_dk.gdshader  #define DK_HIDE：挨过打以后换上（换成 DK 体素画的 8 米块、塌掉的部分丢掉，同 city_bldg_dk）
// 顶点：世界坐标（网格挂原点），UV = 贴图坐标，UV2 = (楼号, 层号)，COLOR = (染色 rgb, a = 烘的环境遮蔽)。
// 层号：0~15 = hr_trim 立面贴图数组第几层；100 = hr_sign 发光招牌；101 = hr_sign 不发光；102 / 103 = 招牌第二页 hr_sign2（发光 / 不发光，版式同第一页）；104 / 105 = 招牌第三页 hr_sign3（发光 / 不发光，密集版式，没贴图时换第一页同类格）；200 = 纯色；201 = 纯色发光；
//   16~23 = 店面室内贴图数组 shop_tex 第 0~7 层（按店种分：咖啡 / 服装 / 便利店 / 药妆 / 餐馆 / 数码 / 书店 / 甜品），当第 10 层（店面）处理。
// 光照和城里的楼同一套（cel_light 两段式 + CEL_BAND），颜色按 sRGB 原值算、最后 srgb_in 统一转（兼容渲染器 / 网页当 sRGB，不转）。
// 夜里亮窗、招牌、店面的参数和城里同名（m_lit_win / m_win_a / m_win_b / m_win_glow / m_sign_glow / shop_glow …），hr_build 每 0.5 秒从 world.mat_bldg 抄。
// 电脑玻璃反射（只在 Forward+）：玻璃像素降粗糙度、给一点高光，引擎的反射探针（hr_build 放的，只照精品楼）加上去；手机 / 网页不走这段。
// 粗糙度 1 = 「场景」的描边记号（cel_ink：< 0.1 才是角色），玻璃最低 0.2 左右，不会被当角色描线。
render_mode depth_draw_opaque, cull_back;
#define CEL_BAND
#include "res://shaders/cel/cel_light.gdshaderinc"
#ifdef DK_HIDE
#include "res://shaders/destruct_kit/dk_hide.gdshaderinc"
#endif

uniform sampler2D bdata : filter_nearest;      // 城里的楼表（city_world_scene._bdata_row）：底 / 顶、能不能拆；精品楼沿用原楼号
uniform sampler2DArray hr_trim : filter_linear_mipmap_anisotropic, repeat_enable;   // 立面贴图数组（手写颜色按 sRGB 原值取）
uniform sampler2D hr_sign : filter_linear_mipmap_anisotropic, repeat_disable;       // 招牌图集
uniform float trim_on = 0.0;                   // 0 = 贴图没载到，走纯色兜底
uniform float sign_on = 0.0;
uniform sampler2D sign2_tex : filter_linear_mipmap_anisotropic, repeat_disable;  // 招牌图集第二页（版式同第一页，_tasks/city_hero/sign_atlas2.json）
uniform bool sign2_on = false;                 // 第二页没绑上时 102 / 103 退回第一页同一格（不缺画面）
uniform sampler2D sign3_tex : filter_linear_mipmap_anisotropic, repeat_disable;  // 招牌图集第三页（版式不同：_tasks/city_hero/sign_atlas3.json，tex_sign3.py 头注）
uniform bool sign3_on = false;                 // 第三页没绑上时 104 / 105 换到第一页同类的格（hr_sign3_fb）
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
// 店面室内贴图数组（第三轮，8 层：0 咖啡 1 服装 2 便利店 3 药妆 4 餐馆 / 居酒屋 5 数码 / 手机 6 书店 / 文具 7 面包 / 甜品；格子同 hr_trim 第 10 层：1 跨 × 店面高，A = 玻璃）。
// 网格层号 16~23 = 这里第 0~7 层；没绑（shop_on = false）退回 hr_trim 第 10 层的通用店面
uniform sampler2DArray shop_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool shop_on = false;
// 第三轮「明亮干净」：玻璃白天的底色 = 城里的玻璃色（m_glass_flat，220 米外老楼同一块色，不断层），
// 上面画一层很淡的天光：楼越高越亮（映天）、斜着看更亮（像 Fresnel）、少数楼一两道很宽很淡的斜光带；两档渲染器都走（不是真反射，电脑的探针反射另外叠）。
// glass_paint = 0 关掉画的天光（只剩平涂玻璃色 + 室内），出问题时 hr_build / 材质上直接调
uniform float glass_paint = 1.0;
uniform float glass_see = 0.34;                // 正对着看透进去看到室内（贴图里的天花灯、隔断）的份量
uniform float frame_lift = 0.45;               // 幕墙 / 窗格贴图里深色的框、层间板往银灰提（少数楼不提，留深色点缀）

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

// 第三页 UV → 第一页同类格的 UV（第三页没绑贴图时兜底）。两页单格像素一样大，导数不用改。
// 第三页：v<0.25 竖招牌 16 格；0.25~0.5 左半竖招牌 8 格、右半横招牌 2×4；0.5~0.75 左半横招牌 2×4、右半灯箱条 4×16；≥0.75 方牌 16×4
// 第一页：横招牌 4×8（v<0.5）、竖招牌 8 格（v 0.75~1，u<0.5）、灯箱条 4×8（u≥0.5，v 0.75~0.875）、方牌 8×2（u≥0.5，v≥0.875）
vec2 hr_sign3_fb(vec2 u) {
	if (u.y < 0.25 || (u.y < 0.5 && u.x < 0.5)) {
		float c = floor(u.x * 16.0);
		float k = mod(c + (u.y < 0.25 ? 0.0 : 16.0), 8.0);
		return vec2((k + fract(u.x * 16.0)) / 16.0, 0.75 + fract(u.y * 4.0) * 0.25);
	}
	if (u.y < 0.75 && (u.y < 0.5 || u.x < 0.5)) {
		float c = floor(fract(u.x * 2.0) * 2.0);
		float r = floor(fract(u.y * 4.0) * 4.0);
		float k = mod(r * 2.0 + c + (u.y < 0.5 ? 0.0 : 8.0), 32.0);
		vec2 l = vec2(fract(u.x * 4.0), fract(u.y * 16.0));
		return vec2((mod(k, 4.0) + l.x) / 4.0, (floor(k / 4.0) + l.y) / 16.0);
	}
	if (u.y < 0.75) {
		float k = mod(floor((u.y - 0.5) * 64.0) * 4.0 + floor((u.x - 0.5) * 8.0), 32.0);
		vec2 l = vec2(fract(u.x * 8.0), fract(u.y * 64.0));
		return vec2(0.5 + (mod(k, 4.0) + l.x) / 8.0, 0.75 + (floor(k / 4.0) + l.y) / 64.0);
	}
	float k = mod(floor((u.y - 0.75) * 16.0) * 16.0 + floor(u.x * 16.0), 16.0);
	vec2 l = vec2(fract(u.x * 16.0), fract(u.y * 16.0));
	return vec2(0.5 + (mod(k, 8.0) + l.x) / 16.0, 0.875 + (floor(k / 8.0) + l.y) / 16.0);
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
	int L = v_layer;
	float bid = float(v_id);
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
		// 16~23 = 店面室内贴图数组 shop_tex 第 0~7 层，往下当第 10 层（店面）一样处理；没绑退回 hr_trim 第 10 层
		bool shop_x = L >= 16;
		vec4 t;
		if (shop_x && shop_on) {
			t = textureGrad(shop_tex, vec3(UV, float(L - 16)), dx, dy);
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
			// 框 / 层间板 / 窗间墙：深的部分往银灰提（浅的墙几乎不动），两成楼不提 = 深色框点缀
			float fl = dot(t.rgb, vec3(0.30, 0.59, 0.11));
			float keep_dark = step(hr_h3(vec3(bid, 5.3, 2.9)), 0.20);
			vec3 lifted = vec3(1.0) - (vec3(1.0) - t.rgb) * 0.55;
			alb = mix(t.rgb, lifted, frame_lift * (1.0 - keep_dark) * smoothstep(0.80, 0.40, fl)) * tint;
		}
		if (L >= 6 && L <= 10) {
			// ---------- 玻璃：每栋楼一个色调（蓝灰 / 青 / 灰），每格深浅差一点，跟着时辰走，夜里亮窗 ----------
			gm = clamp(t.a, 0.0, 1.0);
			vec2 cell = floor(UV);
			float hb = hr_h3(vec3(bid, 3.1, 7.7));
			vec3 gt = hb < 0.40 ? vec3(0.90, 0.95, 1.04) : (hb < 0.70 ? vec3(0.86, 1.00, 0.98) : vec3(0.97, 0.97, 1.00));
			float hc = hr_h3(vec3(cell, bid + 0.5));
			float hf = clamp((v_wp.y - base) / (top - base), 0.0, 1.0);
			// 白天：城里的玻璃色打底（m_glass_flat；没给就用默认浅蓝灰）+ 画的天光 + 透进去一点室内
			vec3 gfl = mix(vec3(0.62, 0.74, 0.90), m_glass_flat.rgb, m_glass_flat.a);
			float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
			vec3 g_hi = mix(gfl, vec3(0.92, 0.96, 1.0) * max(max(gfl.r, gfl.g), gfl.b) / 0.92, 0.55);   // 映天：浅、偏白
			vec3 g_lo = gfl * vec3(0.84, 0.87, 0.92);                                                  // 映街 / 对面楼：深一档
			float vg = clamp(hf * 0.85 + fres * 0.55 + (hc - 0.5) * 0.10, 0.0, 1.0);
			vec3 refl = mix(gfl, mix(g_lo, g_hi, smoothstep(0.05, 0.95, vg)), glass_paint);
			// 一两道很宽很淡的斜光带（六成楼有；沿墙水平米数 + 高度 45° 斜着走）
			vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
			float along = dot(v_wp.xz, normalize(vec2(-wn.z, wn.x) + vec2(1e-4)));
			float dg = (along + v_wp.y) / 38.0 + hr_h3(vec3(bid, 1.7, 4.1)) * 7.0;
			float fd = fract(dg);
			float streak = smoothstep(0.10, 0.0, abs(fd - 0.30)) + 0.6 * smoothstep(0.035, 0.0, abs(fd - 0.47));
			refl = mix(refl, g_hi * 1.05, clamp(streak, 0.0, 1.0) * 0.22 * glass_paint * step(0.4, hr_h3(vec3(bid, 8.2, 0.6))));
			float see = glass_see * (1.0 - fres);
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
				room = mix(lamp * (0.62 + 0.38 * lum), clamp(t.rgb * 1.8, vec3(0.0), vec3(1.0)) * lamp, 0.35) * mix(0.40, 1.0, smoothstep(0.05, 0.95, 1.0 - fract(UV.y)));
			}
			float o = on * gm;
			if (L == 10) {
				// 店面白天以室内为主（货架 / 桌椅 / 灯看得清），只蒙一层淡淡的玻璃色
				vec3 day_s = mix(refl * 0.96, t.rgb * tint, 0.64);
				alb = mix(alb, mix(day_s, room, 0.6 * nightk), gm);
				emit += pow(room, vec3(2.2)) * shop_glow * mix(0.22, 1.0, nightk) * gm;
				lit = gm * nightk;
			} else {
				alb = mix(alb, mix(day, room, 0.85 * o), gm);
				emit += pow(room, vec3(2.2)) * m_win_glow * o;
				lit = o;
			}
		} else if (L == 15) {
			if (t.a < 0.5) {
				discard;
			}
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
		if (L >= 104 && sign3_on) {
			s = textureGrad(sign3_tex, UV, dx, dy);
		} else if (L >= 104 && sign_on > 0.5) {
			s = textureGrad(hr_sign, hr_sign3_fb(UV), dx, dy);     // 第三页没绑：换到第一页同类的格（版式不同，不能照抄 UV）
		} else if (L >= 102 && L <= 103 && sign2_on) {
			s = textureGrad(sign2_tex, UV, dx, dy);
		} else if (sign_on > 0.5) {
			s = textureGrad(hr_sign, UV, dx, dy);
		}
		if (s.a < 0.5) {
			discard;
		}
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
	} else if (L == 201) {
		alb = tint;
		emit += pow(tint, vec3(2.2)) * mix(0.45, 1.6, nightk);
	}
	alb *= ao;
	ALBEDO = srgb_in ? pow(max(alb, vec3(0.0)), vec3(2.2)) : alb;
	EMISSION = emit;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// 电脑档玻璃：反射探针的高光只落在玻璃上，亮着灯的窗不反
	float g = gm * refl_k * (1.0 - 0.8 * lit);
	if (g > 0.002) {
		ROUGHNESS = mix(1.0, glass_rough, min(g, 1.0));      // 夹住：粗糙度掉到 0.1 以下会被描边当成角色
		SPECULAR = min(glass_spec * g, 1.0);
	}
#endif
}
