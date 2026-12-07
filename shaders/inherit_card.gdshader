shader_type canvas_item;
// 上古传承的卡（2026-11-26，scripts/inherit/inherit_card.gd 画）：小丑牌（Balatro）式的卡面——伪 3D 倾斜、按品阶的「版本」、灵丹浮出卡面。
// 一张卡只用这一个材质、一个画布项，靠顶点 UV 的范围分三种东西（都是 inherit_card.gd 的 _draw 里按这个约定画的）：
//   UV 在 4..5：影子（不跟着倾斜，只随抬起 / 倾斜挪一点；两层：贴身的实影 + 远一点的软影）
//   UV 在 2..3：卡本身（一张细分网格，盖住卡 + 四周 margin_px 一圈；那一圈画辉光、卡缘火焰、浮出来的灵丹）
//   UV 在 0..1：卡面上的字（名字 / 品阶章 / 问号 / 新 / 装）——照常画字，只跟着倾斜，翻到背面时藏起来
// 倾斜：顶点着色器里把卡当成一张 3D 平面绕卡心转（tilt.x 左右 / tilt.y 俯仰 / flip 翻面 = 再转 flip × 180°），做透视除法；
// 翻过 90° 时几何按「另一面朝着人」摆（不镜像），片元按 cos 的正负决定画正面还是卡背。
// 品阶效果（tier 0..4）：凡 纸纹 + 边缘柔光 / 灵 玉色流光扫过 / 玄 金属箔斜带（随倾斜走）/ 天 全息彩虹网格 + 闪点 / 神 鎏金霞光（流光丝 + 一道高光扫过 + 绕框光点）+ 金粉 + 卡缘金辉 + 灵丹浮出（soul）。
// tier 5 = 帝阶（2026-12-07，只加不改：凡 → 神五档的分支一行没动）：白金卡身（珠光白，哑光）+ 深空画窗 + 框里一道慢慢漂色的棱彩细线 + 卡缘一线棱彩；
//   不要金粉 / 高光扫过 / 绕框光点（用户否过「油腻」「一闪闪的」），会动的只有色相漂移和一片很淡的珠光。
// locked = 未得：灵丹画成墨影剪影 + 一道问号光扫过；show_back = 卡背（启灵卷轴用）。
// 不读屏幕；噪声查 fx/cine/cine_noise.png（R / B 平滑 fbm，G 一格一个随机数）；时间用脚本喂的 t（树暂停时也走、不会 3600 秒回绕）。
// 网页兼容渲染器：2D 在 sRGB 里画，颜色 uniform 用 source_color，不手写 gamma。

uniform sampler2D icon_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D back_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D back_mono_tex : source_color, filter_linear_mipmap, repeat_disable;   // 启灵：卡背按品阶染色（灰度卡背 × back_tint）
uniform vec4 back_tint : source_color = vec4(0.0);                                      // a = 染多少（0 = 原来的靛蓝卡背）
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_a : source_color = vec4(0.86, 0.89, 0.94, 1.0);   // 品阶主色
uniform vec4 col_b : source_color = vec4(0.62, 0.68, 0.78, 1.0);   // 品阶副色
uniform float tier = 0.0;
uniform vec2 card_px = vec2(300.0, 450.0);     // 卡多大（本地像素）
uniform float margin_px = 75.0;                // 网格比卡四周多出去多少
uniform vec2 tilt = vec2(0.0);                 // 弧度：x 左右转（正 = 右边往里）/ y 俯仰（正 = 下边往里）
uniform float flip = 0.0;                      // 翻面进度：再转 flip × 180°
uniform float show_back = 0.0;                 // 1 = 朝人的这面是卡背
uniform float locked = 0.0;                    // 1 = 未得：墨影剪影
uniform float dim = 0.0;                       // 两侧的卡压暗
uniform float glow = 0.0;                      // 外圈辉光（另加；天 / 神本来就有一圈）
uniform float t = 0.0;
uniform float lift = 0.0;                      // 抬起（本地像素，往上为负）
uniform vec2 zoom = vec2(1.0);                 // 按下压扁 / 弹一下
uniform float aw = 0.0;                        // 已觉醒几个技能（卡底四颗珠亮几颗）
uniform float pips = 1.0;
uniform float perfect = 0.0;                   // 熟练 30 圆满：金边 + 一道光绕边走
uniform float soul = 0.0;                      // 1 = 灵丹浮出卡面（神阶）
uniform float sheen = 0.0;                     // 整张卡闪白（翻出来那一下）
uniform float fx = 1.0;                        // 品阶效果的强度（小卡可以调低）
uniform float persp = 1300.0;                  // 透视焦距（按 300 宽的卡算）
uniform float shadow_a = 1.0;
uniform float show_plate = 1.0;                // 0 = 不画名牌（融合槽里那种不写名字的小卡）
uniform float boost = 0.0;                     // 1 = 天灵加持（古魂）的那一抽：右上角一枚紫火章（正反两面都有）+ 卡角一团紫光
uniform float back_icon = 0.0;                 // 1 = 卡背正中印这枚灵丹 + 品阶色描边（启灵单抽的天 / 神：和卷轴上那格一样）

// ---- 卡片消融（2026-11-27，驱动 scripts/inherit/dissolve_fx.gd）：和卡面共用噪声图 ----
#define DSLV_NOISE noise_tex
#include "res://shaders/inherit_dissolve.gdshaderinc"


float wrap_yaw(float y) {
	float a = atan(sin(y), cos(y));
	if (a > PI * 0.5) {
		a -= PI;
	} else if (a < -PI * 0.5) {
		a += PI;
	}
	return a;
}


void vertex() {
	DSLV_VERTEX
	vec2 c = card_px * 0.5;
	vec2 p = (VERTEX - c) * zoom;
	if (UV.x > 3.5) {
		float up = max(-lift, 0.0);
		VERTEX = c + p * (1.0 + up * 0.0012) + vec2(-tilt.x * 34.0 * card_px.x / 300.0, up * 0.2);
	} else {
		float k = card_px.x / 300.0;
		float yaw = wrap_yaw(tilt.x + flip * PI);
		float pitch = tilt.y;
		vec3 q = vec3(p.x * cos(yaw), p.y, p.x * sin(yaw));
		q = vec3(q.x, q.y * cos(pitch) - q.z * sin(pitch), q.y * sin(pitch) + q.z * cos(pitch));
		float f = persp * k;
		float s = f / max(f + q.z, 1.0);
		VERTEX = c + q.xy * s + vec2(0.0, lift);
	}
}


float sd_rrect(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

vec3 hue_rot(vec3 c, float a) {
	vec3 k = vec3(0.57735);
	float ca = cos(a);
	return c * ca + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - ca);
}

vec3 hsv(float h, float s, float v) {
	vec3 k = clamp(abs(fract(vec3(h) + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return v * mix(vec3(1.0), k, s);
}

vec4 over(vec4 d, vec4 s) {
	float a = s.a + d.a * (1.0 - s.a);
	return vec4((s.rgb * s.a + d.rgb * d.a * (1.0 - s.a)) / max(a, 0.0001), a);
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// 神阶的「霞光」色带（第三轮）：金 → 霞粉 → 淡紫 → 一线青 → 金。不走整圈彩虹（金底上叠绿 / 蓝发浊、俗）
vec3 xia(float h) {
	h = fract(h) * 4.0;
	vec3 c0 = vec3(1.0, 0.84, 0.46);
	vec3 c1 = vec3(1.0, 0.6, 0.52);
	vec3 c2 = vec3(0.8, 0.64, 1.0);
	vec3 c3 = vec3(0.58, 0.94, 0.95);
	vec3 o = mix(c0, c1, smoothstep(0.0, 1.0, h));
	o = mix(o, c2, smoothstep(1.0, 2.0, h));
	o = mix(o, c3, smoothstep(2.0, 3.0, h));
	return mix(o, c0, smoothstep(3.0, 4.0, h));
}

// 帝阶的「棱彩」色带（2026-12-07）：冰青 → 藤紫 → 绯 → 香槟 → 冰青。饱和度压得很低：白金上的一层珠光，不是彩虹
vec3 prism(float h) {
	h = fract(h) * 4.0;
	vec3 c0 = vec3(0.58, 0.87, 1.0);
	vec3 c1 = vec3(0.75, 0.69, 1.0);
	vec3 c2 = vec3(1.0, 0.68, 0.85);
	vec3 c3 = vec3(1.0, 0.89, 0.66);
	vec3 o = mix(c0, c1, smoothstep(0.0, 1.0, h));
	o = mix(o, c2, smoothstep(1.0, 2.0, h));
	o = mix(o, c3, smoothstep(2.0, 3.0, h));
	return mix(o, c0, smoothstep(3.0, 4.0, h));
}

bool back_side() {
	return (cos(tilt.x + flip * PI) < 0.0) != (show_back > 0.5);
}

// 灵丹图标在卡上的样子：c = 图标中心、sz = 边长（参考像素）
vec4 icon_at(vec2 r, vec2 c, float sz) {
	vec2 u = (r - c) / sz + 0.5;
	vec4 s = texture(icon_tex, clamp(u, vec2(0.0), vec2(1.0)));
	float inside = step(0.0, u.x) * step(u.x, 1.0) * step(0.0, u.y) * step(u.y, 1.0);
	return vec4(s.rgb, s.a * inside);
}

// 一格格的闪点（四角星）：n = 每张卡多少格，density = 有星的格子比例
float glints(vec2 uv, float n, float density, float tt) {
	vec2 g = uv * n;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	vec3 rn = textureLod(noise_tex, (mod(id * 8.0 + vec2(3.0, 5.0), 512.0) + 0.5) / 512.0, 0.0).grb;
	float on = step(1.0 - density, rn.x);
	vec2 d = f - (rn.yz - 0.5) * 0.45;
	float tw = max(0.0, sin(tt * 2.6 + rn.x * 37.0));
	float core = max(0.0, 1.0 - length(d) * 10.0);
	float cx = max(0.0, 1.0 - abs(d.x) * 34.0) * max(0.0, 1.0 - abs(d.y) * 3.2);
	float cy = max(0.0, 1.0 - abs(d.y) * 34.0) * max(0.0, 1.0 - abs(d.x) * 3.2);
	return on * tw * (core * 1.6 + cx + cy);
}

// 天灵加持的紫火章（fix2）：p = 相对章心（参考像素，y 朝下）。返回 rgb + 盖多少
const vec3 BOOST_C = vec3(0.78, 0.46, 1.0);
float flame_one(vec2 p, float tt, float wob, float hgt) {
	// 一缕火：p 的原点 = 底下那团圆的圆心（y 朝下），尖在 y = -hgt；越往上被噪声吹得越歪
	float h = clamp(-p.y / hgt, 0.0, 1.0);
	float n = textureLod(noise_tex, vec2(p.x * 0.13 + 0.31, p.y * 0.1 + tt * 0.9), 0.0).r - 0.5;
	p.x += (n * wob + sin(p.y * 3.5 + tt * 8.0) * 0.09) * h * 1.6;
	float d1 = length(p) - 0.5;
	float w = 0.5 * pow(1.0 - h, 1.1);
	float d2 = max(abs(p.x) - w, -hgt - p.y);
	return p.y > 0.0 ? d1 : d2 * 0.8;
}
float flame_d(vec2 p, float tt, float wob) {
	// 中间一大缕 + 两边各一小缕
	float d = flame_one(p - vec2(0.0, 0.35), tt, wob, 1.55);
	d = min(d, flame_one((p - vec2(-0.44, 0.58)) / 0.55, tt * 1.2 + 1.7, wob, 1.3) * 0.55);
	d = min(d, flame_one((p - vec2(0.44, 0.58)) / 0.55, tt * 1.1 + 4.2, wob, 1.3) * 0.55);
	return d;
}
vec4 boost_mark(vec2 p, float tt, float aaw) {
	float dr = length(p);
	float disc = clamp(0.5 - (dr - 25.0) / aaw, 0.0, 1.0);
	vec3 c = mix(vec3(0.17, 0.05, 0.26), vec3(0.06, 0.02, 0.1), smoothstep(-22.0, 24.0, p.y));
	float ring = 1.0 - smoothstep(1.5, 1.5 + aaw, abs(dr - 23.3));
	vec2 fp = p / 14.0 - vec2(0.0, 0.2);
	float fo = flame_d(fp, tt, 0.6) * 14.0;
	float fi = flame_one((fp - vec2(0.0, 0.62)) / 0.5, tt * 1.3 + 3.1, 0.4, 1.1) * 7.0;
	float a_o = clamp(0.5 - fo / aaw, 0.0, 1.0);
	float a_i = clamp(0.5 - fi / aaw, 0.0, 1.0);
	float flick = 0.88 + 0.12 * sin(tt * 11.0) * sin(tt * 7.3 + 1.0);
	c += BOOST_C * exp(-max(fo, 0.0) * 0.22) * 0.45 * (1.0 - a_o);          // 火外面一圈紫光
	vec3 fc = mix(vec3(0.62, 0.26, 0.95), vec3(0.95, 0.62, 1.0), smoothstep(-16.0, 10.0, p.y)) * flick;
	c = mix(c, fc, a_o);
	c = mix(c, vec3(1.0, 0.92, 1.0), a_i);
	c = mix(c, mix(BOOST_C, vec3(1.0), 0.4), ring);
	return vec4(c, disc);
}


void fragment() {
	vec4 vc = COLOR;
	if (UV.x < 1.5) {
		// 卡面上的字：跟着倾斜（顶点里做了），翻到背面时藏起来，两侧的卡跟着压暗
		if (back_side()) {
			COLOR.a = 0.0;
		}
		COLOR.rgb *= 1.0 - dim * 0.62;
		COLOR = dslv_apply(COLOR, 1.0);
	} else {
		float k = card_px.x / 300.0;
		vec2 hb = card_px * 0.5 / k;                    // 参考半宽高（300 × 450 的卡 = 150, 225）
		vec2 quad = card_px + vec2(margin_px * 2.0);
		bool is_shadow = UV.x > 3.5;
		vec2 q = UV - (is_shadow ? vec2(4.0) : vec2(2.0));
		vec2 lp = q * quad - vec2(margin_px);           // 相对卡左上角（本地像素）
		lp = dslv_warp(lp);
		vec2 r = (lp - card_px * 0.5) / k;              // 以卡心为原点（参考像素）
		vec2 cuv = lp / card_px;                         // 卡上的 0..1
		float aaw = max(fwidth(r.x), 0.3);
		if (is_shadow) {
			float up = max(-lift, 0.0) / k;
			float cyaw = abs(cos(tilt.x + flip * PI));
			vec2 hb2 = vec2(hb.x * max(cyaw, 0.04), hb.y);
			float s1 = sd_rrect(r - vec2(0.0, 7.0 + up * 0.1), hb2, 22.0);
			float s2 = sd_rrect(r - vec2(0.0, 22.0 + up * 0.45), hb2, 22.0);
			float a1 = (1.0 - smoothstep(-6.0, 9.0 + up * 0.2, s1)) * 0.5;
			float a2 = (1.0 - smoothstep(-26.0, 40.0 + up * 0.6, s2)) * 0.34;
			float sa = max(a1, a2) * shadow_a * (1.0 - dim * 0.4);
			COLOR = vec4(0.0, 0.0, 0.0, sa) * vc;
			COLOR = dslv_shadow(COLOR);
		} else {
			vec3 ca = col_a.rgb;
			vec3 cb = col_b.rgb;
			float sd = sd_rrect(r, hb, 22.0);
			float card_a = clamp(0.5 - sd / aaw, 0.0, 1.0);
			float od = max(sd, 0.0);
			float pulse = 0.5 + 0.5 * sin(t * 2.3);
			bool backv = back_side();
			bool is_soul = soul > 0.5 && locked < 0.5 && !backv;

			// ---- 外圈辉光：天 / 神本来就有，另加 glow；未得、压暗的弱下去 ----
			float base_g = tier > 3.5 ? 0.62 : (tier > 2.5 ? 0.46 : (tier > 1.5 ? 0.16 : 0.0));
			if (tier > 4.5) {
				base_g = 0.5;      // 帝：白光比金光显亮，收一点
			}
			if (backv) {
				base_g = 0.0;
			}
			float gl = (base_g * (0.8 + 0.2 * pulse) + glow) * (1.0 - dim * 0.85) * (1.0 - locked * 0.75);
			// 网格外沿收到 0（辉光再亮也不会被网格边切出一个方框）
			vec2 qd = min(lp + vec2(margin_px), card_px + vec2(margin_px) - lp) / k;
			float edge_fade = smoothstep(0.0, margin_px / k * 0.75, min(qd.x, qd.y));
			float ga = gl * exp(-od / (13.0 + 12.0 * clamp(glow, 0.0, 1.2))) * edge_fade;
			vec3 gcol = mix(ca, vec3(1.0), 0.18);
			vec4 acc = vec4(gcol, clamp(ga, 0.0, 1.0) * (1.0 - card_a));

			if (tier > 4.5 && locked < 0.5 && !backv) {
				// ---- 帝阶：卡缘只有贴边一线棱彩（色相绕着卡慢慢走）+ 一层很薄的晕；没有往上升的光丝和金屑 ----
				float ang5 = atan(r.y / hb.y, r.x / hb.x) / TAU;
				vec3 pc5 = prism(ang5 * 2.0 - t * 0.025);
				float fl5 = (exp(-od / 3.0) * 0.8 + exp(-od / 15.0) * 0.2) * smoothstep(-2.0, 2.0, sd) * fx * (1.0 - dim * 0.6);
				float gridk5 = smoothstep(0.0, 12.0, min(qd.x, qd.y));
				acc = over(acc, vec4(mix(pc5, vec3(1.0), 0.12), clamp(fl5, 0.0, 1.0) * (1.0 - card_a) * gridk5));
			}
			// ---- 神阶：卡缘的金辉（第三轮重做，原来是一圈噪声火焰——糊、脏）：贴边一道细亮线 + 一缕缕往上升的光丝 + 几颗升起来的金屑 ----
			if (tier > 3.5 && tier < 4.5 && locked < 0.5 && !backv) {
				float topk = smoothstep(hb.y * 0.55, -hb.y, r.y);
				float hair = exp(-od / 3.2) * 0.85;
				vec2 fu = vec2(r.x * 0.0058, r.y * 0.0016 + t * 0.06);
				float w1 = texture(noise_tex, fu).r;
				float w2 = texture(noise_tex, fu * vec2(1.7, 1.2) + vec2(0.43, t * 0.035)).b;
				float wsp = smoothstep(0.36, 0.86, w1 * 0.62 + w2 * 0.38);
				float reach = mix(7.0, 46.0, topk * topk) * (0.55 + 0.75 * wsp);
				float rise = wsp * exp(-od / reach * 2.4) * (0.2 + 0.8 * topk);
				// 金屑：一格一颗，沿着 y 往上漂、漂到头淡掉
				vec2 mg = vec2(r.x / 26.0, (r.y + t * 22.0) / 34.0);
				vec2 mid = floor(mg);
				vec3 mr = textureLod(noise_tex, (mod(mid * 7.0 + vec2(1.0, 3.0), 512.0) + 0.5) / 512.0, 0.0).grb;
				vec2 md = fract(mg) - 0.5 - (mr.yz - 0.5) * 0.6;
				float mote = step(0.78, mr.x) * max(0.0, 1.0 - length(md * vec2(26.0, 34.0)) / 2.6) * (0.5 + 0.5 * sin(t * 3.0 + mr.x * 40.0));
				mote *= exp(-od / 30.0) * step(0.5, od) * (0.3 + 0.7 * topk);
				float fl = (hair + rise * 0.62) * smoothstep(-2.0, 2.0, sd) * fx * (1.0 - dim * 0.6);
				vec3 fc = mix(vec3(1.0, 0.7, 0.3), vec3(1.0, 0.96, 0.8), clamp(fl * 1.3, 0.0, 1.0));
				float gridk = smoothstep(0.0, 12.0, min(qd.x, qd.y));
				acc = over(acc, vec4(fc, clamp(fl, 0.0, 1.0) * (1.0 - card_a) * gridk));
				acc = over(acc, vec4(vec3(1.0, 0.94, 0.72), clamp(mote * fx * (1.0 - dim * 0.6), 0.0, 1.0) * (1.0 - card_a) * gridk));
			}

			// ---- 天灵加持：右上卡角往外冒一团紫光（正反两面；章本身画在卡面上，见下）----
			if (boost > 0.5) {
				vec2 bq = r - vec2(hb.x - 37.0, -hb.y + 37.0);
				float bfn = texture(noise_tex, vec2(r.x * 0.012, r.y * 0.008 + t * 0.7)).r;
				float bdd = length(bq * vec2(1.0, 0.75) + vec2(0.0, 12.0));
				float bga = exp(-bdd / 30.0) * (0.5 + 0.5 * bfn) * (1.0 - dim * 0.8);
				acc = over(acc, vec4(mix(BOOST_C, vec3(1.0), 0.2), clamp(bga * 1.1, 0.0, 1.0) * (1.0 - card_a) * edge_fade));
			}

			// 卡面只在卡里面（和贴着卡边的一圈：抗锯齿 + 2×2 像素块别跨进分支）算；外面那一大圈 margin 只有辉光 / 火焰 / 浮出的灵丹
			vec3 col = vec3(0.0);
			if (sd < max(6.0, aaw * 3.0)) {
			if (backv) {
				// ---- 卡背：贴图 + 随倾斜扫过的金箔光 ----
				vec4 b = texture(back_tex, cuv);
				col = b.rgb;
				vec3 band_c = vec3(1.0, 0.9, 0.68);
				if (back_tint.a > 0.001) {
					vec3 bm = texture(back_mono_tex, cuv).rgb;
					col = mix(col, bm * back_tint.rgb * 1.3, back_tint.a);
					b.rgb = mix(b.rgb, bm, back_tint.a);
					band_c = mix(band_c, mix(back_tint.rgb, vec3(1.0), 0.5), back_tint.a);
				}
				float band = sin((cuv.x * 0.9 + cuv.y * 0.6) * 7.0 + tilt.x * 9.0 + tilt.y * 6.0 + t * 0.7);
				col += band_c * pow(max(band, 0.0), 10.0) * 0.4 * smoothstep(0.2, 0.65, luma(b.rgb));
				col += ca * glow * 0.25 * smoothstep(0.3, 0.8, luma(b.rgb));
				if (tier > 4.5 && back_tint.a > 0.001) {
					// 帝（2026-12-07，只有融合 / 合成揭晓时翻出来）：「灰度卡背 × 本阶色」在帝阶是一张炭黑的卡（本阶色近白，乘不出颜色）——
					// 整张重新上色：白金的底、金线、米白的云纹，和图鉴古卷里帝阶的卡背（codex_book.BACK_PAL 第 6 项）一个配色。
					// 灰度图里的层次：0.11 角花 / 0.19 底 / 0.8 ~ 0.85 线 / 1.0 云。箔光和辉光各只留一点（哑光，线别被冲成白的）
					float l5 = luma(b.rgb);
					vec3 pb5 = mix(vec3(0.5, 0.54, 0.67), mix(vec3(0.77, 0.795, 0.865), vec3(0.67, 0.7, 0.79), cuv.y), smoothstep(0.1, 0.19, l5));
					pb5 = mix(pb5, vec3(0.86, 0.67, 0.33), smoothstep(0.3, 0.7, l5));
					pb5 = mix(pb5, vec3(1.0, 0.985, 0.95), smoothstep(0.88, 0.97, l5));
					pb5 += vec3(1.0, 0.95, 0.82) * pow(max(band, 0.0), 10.0) * 0.12 * smoothstep(0.2, 0.65, l5);
					pb5 *= 1.0 + 0.06 * clamp(glow, 0.0, 1.5);
					col = mix(col, pb5, back_tint.a);
				}
				if (back_icon > 0.5) {
					// 卡背正中印这枚灵丹（和卷轴上那格一样）：后面垫一圈暗、外沿一圈品阶色光边（高几级 mip 当「膨胀」用，便宜）
					vec2 bc = vec2(0.0, -4.0);
					float bsz = 214.0;
					vec2 bu = (r - bc) / bsz + 0.5;
					float bin = step(0.0, bu.x) * step(bu.x, 1.0) * step(0.0, bu.y) * step(bu.y, 1.0);
					vec4 bi = texture(icon_tex, clamp(bu, vec2(0.0), vec2(1.0))) * bin;
					float bh = textureLod(icon_tex, clamp(bu, vec2(0.0), vec2(1.0)), 3.2).a * bin;
					vec3 tcol = back_tint.a > 0.001 ? back_tint.rgb : ca;
					col = mix(col, col * 0.22, smoothstep(0.02, 0.45, bh) * 0.85);
					col += mix(tcol, vec3(1.0), 0.45) * clamp((bh - bi.a) * 2.6, 0.0, 1.0) * (0.8 + 0.2 * pulse);
					col = mix(col, bi.rgb, bi.a);
				}
				card_a *= clamp(b.a * 1.4, 0.0, 1.0);
			} else {
				// ---- 金属边的颜色（按品阶；圆满 = 金；未得压灰）----
				vec3 metal = vec3(0.74, 0.76, 0.8);
				if (tier > 0.5) { metal = mix(ca, vec3(1.0), 0.32); }
				if (tier > 1.5) { metal = mix(vec3(0.78, 0.88, 1.0), ca, 0.35); }
				if (tier > 2.5) { metal = mix(vec3(1.0, 0.84, 0.52), ca, 0.4); }
				if (tier > 3.5) { metal = vec3(1.0, 0.8, 0.34); }
				if (tier > 4.5) { metal = vec3(0.93, 0.94, 0.97); }      // 帝：白金
				metal = mix(metal, vec3(1.0, 0.82, 0.38), perfect);
				if (locked > 0.5) { metal = mix(metal, vec3(luma(metal)) * 0.6, 0.55); }

				// ---- 底：品阶色压暗的竖向渐变 + 云纹 + 纸纹 ----
				vec3 top_c = mix(vec3(0.06), ca * 0.46, 0.78);
				vec3 bot_c = mix(vec3(0.025), cb * 0.17, 0.8);
				if (tier > 3.5) {
					// 神：底色定死在金 → 赤（彩光另外叠，别去转底色的色相：暗红一转就成了橄榄绿）
					top_c = vec3(0.42, 0.25, 0.06);
					bot_c = vec3(0.2, 0.045, 0.03);
				}
				if (tier < 0.5) {
					top_c = vec3(0.34, 0.35, 0.38);
					bot_c = vec3(0.13, 0.135, 0.15);
				}
				col = mix(top_c, bot_c, smoothstep(-0.1, 1.05, cuv.y));
				float cl = texture(noise_tex, cuv * vec2(0.55, 0.8) + vec2(t * 0.004, -t * 0.007)).r;
				col *= 0.78 + 0.45 * cl;
				float grain = texture(noise_tex, cuv * vec2(1.6, 2.4)).g;
				col *= mix(1.0, 0.82 + 0.3 * grain, tier < 0.5 ? 0.9 : 0.3);
				if (tier > 4.5) {
					// 帝：白金底——珠光白 → 银灰，哑光；云纹压得很淡（只留一点深浅），再罩一层静止的、几乎看不出的棱彩底晕
					col = mix(vec3(0.9, 0.905, 0.925), vec3(0.68, 0.7, 0.76), smoothstep(-0.1, 1.05, cuv.y));
					col *= 0.94 + 0.1 * cl;
					col *= mix(vec3(1.0), 0.86 + 0.2 * prism(cuv.x * 0.45 + cuv.y * 0.3 + 0.1), 0.5);
				}
				if (locked > 0.5) {
					col = mix(col, vec3(luma(col)) * 0.7, 0.55);
				}

				// ---- 画窗：一团品阶色的光（天 / 神再加放射光）----
				vec2 wc = vec2(0.0, -40.0);
				float sdw = sd_rrect(r - wc, vec2(128.0, 148.0), 18.0);
				float in_w = clamp(0.5 - sdw / aaw, 0.0, 1.0);
				float rd = length((r - wc) / vec2(132.0, 152.0));
				vec3 wcol = mix(ca * 0.72, cb * 0.1, smoothstep(0.0, 1.2, rd));
				if (tier < 0.5) {
					wcol = mix(vec3(0.62, 0.64, 0.68), vec3(0.18, 0.185, 0.2), smoothstep(0.0, 1.2, rd));
				}
				if (tier > 3.5) {
					// 神：画窗里一轮日晕（金芯 → 赤 → 暗），外面一圈细光环
					wcol = mix(vec3(1.0, 0.74, 0.3), vec3(0.5, 0.14, 0.05), smoothstep(0.0, 0.75, rd));
					wcol = mix(wcol, vec3(0.13, 0.035, 0.03), smoothstep(0.55, 1.25, rd));
					wcol += vec3(1.0, 0.86, 0.5) * (1.0 - smoothstep(0.0, 0.018, abs(rd - 0.8))) * 0.3;
				}
				if (tier > 4.5) {
					// 帝：画窗是一方深空（冰白的芯 → 靛青 → 近黑），衬白金的卡身；外面一圈细环
					wcol = mix(vec3(0.72, 0.83, 1.0), vec3(0.19, 0.24, 0.45), smoothstep(0.0, 0.7, rd));
					wcol = mix(wcol, vec3(0.045, 0.05, 0.1), smoothstep(0.5, 1.22, rd));
					wcol += vec3(0.8, 0.9, 1.0) * (1.0 - smoothstep(0.0, 0.018, abs(rd - 0.8))) * 0.2;
				}
				float ang = atan(r.y - wc.y, r.x - wc.x);
				float rays = pow(0.5 + 0.5 * sin(ang * 12.0 + t * 0.45), 5.0) * step(2.5, tier);
				wcol += ca * rays * 0.32 * (1.0 - smoothstep(0.1, 1.25, rd));
				wcol *= 0.86 + 0.28 * cl;
				col = mix(col, wcol, in_w * (locked > 0.5 ? 0.45 : 1.0));
				float wl = 1.0 - smoothstep(0.9, 0.9 + aaw, abs(sdw));
				col = mix(col, metal * 0.8, wl * 0.55);

				// ---- 灵丹（未得 = 墨影剪影；神阶 = 窗里只留一个暗印，真身浮出卡面，见最后）----
				float isz = 244.0;
				vec2 ic_c = wc + vec2(0.0, 4.0);
				vec4 ic = icon_at(r, ic_c, isz);
				float ish = icon_at(r, ic_c + vec2(8.0, 13.0), isz).a;
				col = mix(col, col * 0.28, ish * (is_soul ? 0.2 : 0.55));
				if (locked > 0.5) {
					float rim = clamp(ic.a - icon_at(r, ic_c + vec2(-3.5, 4.5), isz).a, 0.0, 1.0);
					float sw = fract((cuv.x * 0.7 - cuv.y * 0.45) * 0.8 - t * 0.17);
					float shine = smoothstep(0.0, 0.05, sw) * (1.0 - smoothstep(0.05, 0.15, sw));
					vec3 ink = vec3(0.03, 0.03, 0.045) + ca * shine * 0.26;
					ink += mix(ca, vec3(1.0), 0.3) * rim * 0.55;
					col = mix(col, ink, ic.a);
				} else if (is_soul) {
					col = mix(col, ic.rgb * 0.16 + ca * 0.1, ic.a * 0.92);
				} else {
					col = mix(col, ic.rgb, ic.a);
				}
				float onicon = (locked > 0.5 || is_soul) ? 0.0 : ic.a;

				// ---- 金属外框（斜面高光 + 中间一道刻线）+ 里面一道细线 + 四角菱花 + 顶上一颗宝石 ----
				vec2 nrm = normalize(r / hb + vec2(0.0001));
				float bev = 0.7 + 0.42 * dot(nrm, normalize(vec2(-0.55, -0.85)));
				float frame = smoothstep(-11.0 - aaw, -11.0, sd);
				float groove = 1.0 - smoothstep(0.45, 0.45 + aaw, abs(sd + 5.5));
				col = mix(col, metal * bev * (1.0 - groove * 0.5), frame);
				float il = 1.0 - smoothstep(0.7, 0.7 + aaw, abs(sd + 16.5));
				col = mix(col, metal * 0.9, il * 0.8);
				vec2 cr = abs(r) - (hb - vec2(28.0));
				float dd = abs(cr.x) + abs(cr.y);
				col = mix(col, metal * bev, 1.0 - smoothstep(8.0, 8.0 + aaw, dd));
				col = mix(col, mix(ca, vec3(1.0), 0.2) * (0.75 + 0.25 * pulse), 1.0 - smoothstep(3.5, 3.5 + aaw, dd));
				vec2 gp = r - vec2(0.0, -hb.y + 6.0);
				float gd = abs(gp.x) * 0.75 + abs(gp.y);
				col = mix(col, metal * 1.05, 1.0 - smoothstep(14.0, 14.0 + aaw, gd));
				col = mix(col, mix(ca, vec3(1.0), 0.3 + 0.25 * pulse), 1.0 - smoothstep(8.5, 8.5 + aaw, gd));
				if (tier > 4.5) {
					// 帝：白金卡身上亮线不显——外框的斜面收成哑光；里面那道细线、四角菱花心、顶上宝石心换成慢慢漂色的棱彩（绕卡一圈约四十秒，不闪）
					float ang5b = atan(r.y / hb.y, r.x / hb.x) / TAU;
					vec3 pc5b = prism(ang5b * 2.0 - t * 0.025);
					pc5b = pc5b * pc5b;      // 白底上粉彩色压不住：平方一下（深一档、饱和一点），还是柔的
					if (locked > 0.5) { pc5b = vec3(luma(pc5b)) * 0.8; }
					col = mix(col, metal * (0.74 + 0.26 * bev) * (1.0 - groove * 0.32), frame);
					col = mix(col, pc5b * 0.92, il * 0.95);
					col = mix(col, metal * (0.8 + 0.2 * bev), 1.0 - smoothstep(8.0, 8.0 + aaw, dd));
					col = mix(col, pc5b * 0.9, 1.0 - smoothstep(3.5, 3.5 + aaw, dd));
					col = mix(col, metal * (0.84 + 0.2 * bev), 1.0 - smoothstep(14.0, 14.0 + aaw, gd));
					col = mix(col, pc5b * 0.92, 1.0 - smoothstep(8.5, 8.5 + aaw, gd));
				}

				// ---- 品阶章（左上一枚圆章；字是 inherit_card.gd 写的）----
				float ds = length(r - vec2(-hb.x + 37.0, -hb.y + 37.0));
				vec3 seal_fill = mix(cb * 0.3, vec3(0.03), 0.35);
				if (tier > 4.5) { seal_fill = vec3(0.07, 0.08, 0.135); }      // 帝：章底是墨青（别跟着副色发紫）
				col = mix(col, seal_fill, 1.0 - smoothstep(24.0, 24.0 + aaw, ds));
				col = mix(col, metal * bev, 1.0 - smoothstep(1.8, 1.8 + aaw, abs(ds - 23.0)));
				col = mix(col, metal * 0.65, 1.0 - smoothstep(0.6, 0.6 + aaw, abs(ds - 18.5)));

				// ---- 名牌（下面一条暗底 + 细边；名字是 inherit_card.gd 写的）----
				vec2 pc = vec2(0.0, hb.y - 66.0);
				float sdp = sd_rrect(r - pc, vec2(128.0, 26.0), 10.0) + (1.0 - show_plate) * 1000.0;
				float inp = clamp(0.5 - sdp / aaw, 0.0, 1.0);
				vec3 plate_fill = mix(cb * 0.14, vec3(0.02), 0.55);
				if (tier > 4.5) { plate_fill = vec3(0.055, 0.06, 0.1); }
				col = mix(col, plate_fill, inp * 0.9);
				col = mix(col, metal * 0.95, (1.0 - smoothstep(1.1, 1.1 + aaw, abs(sdp))) * 0.9);
				vec2 pe = abs(r - pc) - vec2(128.0, 0.0);
				float pdd = abs(pe.x) + abs(pe.y);
				col = mix(col, metal * bev, 1.0 - smoothstep(9.0, 9.0 + aaw, pdd));

				// ---- 觉醒珠：卡底四颗，亮几颗 = 觉醒几个技能 ----
				if (pips > 0.5 && locked < 0.5 && tier < 4.5) {
					for (int i = 0; i < 4; i++) {
						vec2 pp = r - vec2((float(i) - 1.5) * 27.0, hb.y - 26.0);
						float d2 = abs(pp.x) + abs(pp.y);
						float lit = step(float(i) + 0.5, aw);
						float body = 1.0 - smoothstep(7.5, 7.5 + aaw, d2);
						vec3 on_c = mix(ca, vec3(1.0), 0.35 + 0.25 * sin(t * 3.2 + float(i) * 1.3));
						col = mix(col, mix(vec3(0.05, 0.05, 0.06), on_c, lit), body);
						col = mix(col, metal, (1.0 - smoothstep(0.9, 0.9 + aaw, abs(d2 - 7.5))) * 0.9);
						col += ca * lit * exp(-d2 * 0.15) * 0.55;
					}
				} else if (pips > 0.5 && locked < 0.5) {
					// 帝：卡底是白金，暗珠看着像「亮着」——没亮的是一个浅凹槽（暗一点的银 + 墨青细边），亮了的填一颗棱彩（四颗 = 棱彩的四个色，不闪不发光）
					for (int i = 0; i < 4; i++) {
						vec2 pp = r - vec2((float(i) - 1.5) * 27.0, hb.y - 26.0);
						float d2 = abs(pp.x) + abs(pp.y);
						float lit = step(float(i) + 0.5, aw);
						float body = 1.0 - smoothstep(7.5, 7.5 + aaw, d2);
						vec3 pk = prism(float(i) * 0.25 + 0.03);
						vec3 on_c = mix(pk * pk, vec3(1.0), 0.5 * (1.0 - smoothstep(0.0, 5.0, d2 + pp.y * 0.8)));
						col = mix(col, mix(vec3(0.7, 0.715, 0.765), on_c, lit), body);
						col = mix(col, vec3(0.17, 0.19, 0.29), (1.0 - smoothstep(0.9, 0.9 + aaw, abs(d2 - 7.5))) * mix(0.5, 0.9, lit));
					}
				}
				float plate = max(inp, 1.0 - smoothstep(20.0, 30.0, ds));      // 名牌 / 品阶章上效果弱一点（字要看得清）

				// ---- 品阶效果 ----
				float fxa = fx * (1.0 - locked * 0.7) * (1.0 - plate * 0.7);
				if (tier < 0.5) {
					// 凡：边缘一圈柔光
					float rim2 = exp(-abs(sd + 2.0) * 0.12) * (1.0 - frame * 0.5);
					col += vec3(0.9, 0.92, 1.0) * rim2 * 0.12 * fxa;
				} else if (tier < 1.5) {
					// 灵：玉色流光，三秒多扫过一次（宽光 + 前面一道细亮线）
					float ph = fract(t * 0.29);
					float d = (cuv.x * 0.8 + cuv.y * 0.55) - (ph * 2.6 - 0.5);
					float band = exp(-d * d * 70.0) * 0.36 + exp(-(d + 0.1) * (d + 0.1) * 500.0) * 0.5;
					col += mix(ca, vec3(1.0), 0.55) * band * (0.4 + 0.6 * max(onicon, frame)) * fxa;
					col += ca * glints(cuv + vec2(0.0, t * 0.01), 9.0, 0.12, t) * 0.35 * fxa;
				} else if (tier < 2.5) {
					// 玄：金属箔——斜向细条带 + 一道宽亮带，都跟着倾斜走
					float f = sin((cuv.x - cuv.y * 0.75) * 22.0 + tilt.x * 18.0 - tilt.y * 12.0 + t * 0.3);
					float fb = smoothstep(0.4, 1.0, f);
					float br = (cuv.x + cuv.y * 0.45) - 0.72 - tilt.x * 2.4 + tilt.y * 1.4 - sin(t * 0.4) * 0.25;
					float broad = exp(-br * br * 9.0);
					vec3 foil = mix(cb, vec3(1.0), 0.55);
					float onbg = 1.0 - onicon * 0.65;
					col += foil * (fb * 0.2 * onbg + broad * 0.3 * (0.4 + 0.6 * onbg)) * fxa;
					col = mix(col, col * vec3(0.82, 0.95, 1.18), onbg * 0.4 * fxa);
					col += vec3(1.0) * fb * frame * 0.25 * fxa;
				} else if (tier < 3.5) {
					// 天：全息——彩虹按位置和倾斜流动 + 菱格 + 闪点
					float h = fract(cuv.x * 0.85 + cuv.y * 0.6 + tilt.x * 1.1 - tilt.y * 0.8 + t * 0.035);
					vec3 rb = hsv(h, 0.62, 1.0);
					vec2 gg = abs(fract(vec2(cuv.x * 9.0 + cuv.y * 6.0, cuv.y * 13.5 - cuv.x * 4.0)) - 0.5);
					float grid = smoothstep(0.43, 0.5, max(gg.x, gg.y));
					float holo = (0.3 + 0.35 * grid) * (1.0 - onicon * 0.6);
					col = mix(col, col * 0.7 + rb * 0.45, holo * fxa);
					// 一道宽的彩光斜着扫过灵丹（小丑牌的全息：光从画上走过去才像）
					float sw3 = (cuv.x * 0.9 - cuv.y * 0.55) - (tilt.x * 1.6 - tilt.y * 1.1) - (fract(t * 0.16) * 2.4 - 0.9);
					float sweep3 = exp(-sw3 * sw3 * 22.0);
					col = mix(col, 1.0 - (1.0 - col) * (1.0 - rb * 0.6), sweep3 * (0.28 + 0.3 * onicon) * fxa);
					col += rb * frame * 0.3 * fxa;
					col += vec3(1.0) * glints(cuv + tilt * 0.08, 8.0, 0.16, t) * 0.8 * fxa;
				} else if (tier > 4.5) {
					// 帝（2026-12-07）：白金 + 棱彩，哑光素净——没有金粉、没有扫过去的高光、没有绕框的光点。
					//   会动的只有两样，都很慢：① 卡身上一片很宽很淡的珠光，随倾斜挪、自己三十秒漂一个来回 ② 框里那道棱彩细线的色相（画框时已经上了色）
					vec2 tl5 = vec2(tilt.x, tilt.y);
					float face5 = (1.0 - frame) * (1.0 - in_w);
					float pb5 = (cuv.x * 0.8 + cuv.y * 0.5) - 0.65 - tl5.x * 1.6 + tl5.y * 1.0 - sin(t * 0.21) * 0.35;
					float pearl5 = exp(-pb5 * pb5 * 5.0);
					vec3 pt5 = prism(cuv.x * 0.4 + cuv.y * 0.3 + tl5.x * 0.6 + t * 0.012);
					col = mix(col, col * (0.9 + 0.2 * pt5), pearl5 * 0.6 * face5 * fxa);
					col += vec3(1.0) * pearl5 * 0.03 * face5 * fxa;
					// 框：随倾斜一点点明暗（比神阶的金框收得多）
					float tilt5 = 0.5 + 0.5 * sin((cuv.x - cuv.y) * 2.6 + tl5.x * 5.0 - tl5.y * 3.5 + t * 0.12);
					col = mix(col, col * (0.95 + 0.08 * tilt5), frame * fxa);
				} else {
					// 神（第三轮重做，用户：「神品卡的流光效果跟质感有点不够好看」）：鎏金 + 霞光。原来是整圈彩虹的 polychrome——金底上一道道粉紫青的直条，花、脏。
					//   现在主调只有金：① 底上一层压得很低的霞光（金 / 霞粉 / 淡紫，按亮度加权）② 两层被噪声推歪的细光丝慢慢淌过去（流光）
					//   ③ 一道利落的高光隔几秒斜着扫过整张卡（白金芯 + 金色宽晕，两侧一线霞粉 / 青的色散）④ 金框：一颗拖着长尾的光点绕框走 + 斜面随倾斜变亮
					vec2 tl = vec2(tilt.x, tilt.y);
					float face = (1.0 - frame * 0.85) * (1.0 - il * 0.5);
					float hh = cuv.x * 0.55 + cuv.y * 0.4 + tl.x * 0.8 - tl.y * 0.5 + t * 0.03;
					float lum4 = luma(col);
					col += xia(hh) * (0.05 + 0.3 * smoothstep(0.05, 0.5, lum4)) * 0.42 * face * (1.0 - onicon * 0.55) * fxa;
					// 流光：两层宽而柔的绸光慢慢淌过去（噪声只轻轻推一下——推狠了、收细了就成了闪电裂纹，卡上不要那个）
					vec2 wq = cuv * vec2(1.0, 1.5);
					vec2 wn = texture(noise_tex, wq * 0.11 + vec2(t * 0.006, -t * 0.009)).rb - 0.5;
					float f1 = sin((wq.x * 1.05 - wq.y * 0.8) * 4.2 + wn.x * 3.2 + tl.x * 6.0 - tl.y * 4.0 + t * 0.42);
					float f2 = sin((wq.x * 0.6 + wq.y * 0.95) * 3.1 + wn.y * 3.6 - tl.x * 4.5 + t * 0.3 + 1.7);
					float silk = pow(max(f1, 0.0), 6.0) * 0.5 + pow(max(f2, 0.0), 8.0) * 0.36;
					col += mix(vec3(1.0, 0.84, 0.48), xia(hh + 0.2), 0.3) * silk * face * (1.0 - onicon * 0.75) * 0.34 * fxa;
					// 高光扫过
					float sw4 = (cuv.x * 0.9 - cuv.y * 0.5) - (tl.x * 1.5 - tl.y * 1.0) - (fract(t * 0.19 + 0.35) * 3.4 - 1.2);
					float core4 = exp(-sw4 * sw4 * 1100.0);
					float halo4 = exp(-sw4 * sw4 * 22.0);
					col += vec3(1.0, 0.97, 0.88) * core4 * 0.75 * fxa;
					col += vec3(1.0, 0.82, 0.45) * halo4 * 0.2 * (0.5 + 0.5 * face) * fxa;
					col += vec3(1.0, 0.55, 0.6) * exp(-(sw4 + 0.055) * (sw4 + 0.055) * 420.0) * 0.2 * face * fxa;
					col += vec3(0.5, 0.95, 1.0) * exp(-(sw4 - 0.055) * (sw4 - 0.055) * 420.0) * 0.16 * face * fxa;
					// 龙鳞暗纹：平时几乎看不见，光淌过 / 扫过的地方才亮起来（烫金的质感靠这个）
					vec2 sg = vec2(cuv.x * 12.0, cuv.y * 20.0);
					sg.x += 0.5 * mod(floor(sg.y), 2.0);
					vec2 sf = fract(sg) - vec2(0.5, 1.0);
					float sdl = abs(length(sf * vec2(1.0, 0.9)) - 0.6);
					float scl = 1.0 - smoothstep(0.02, 0.09, sdl);
					col += vec3(1.0, 0.82, 0.44) * scl * (0.035 + 0.55 * halo4 + 0.5 * silk) * face * (1.0 - onicon) * (1.0 - in_w * 0.55) * fxa;
					// 金框：斜面随倾斜一明一暗（像真的金属在转）+ 一颗拖长尾的光点顺时针绕框走
					float tiltl = 0.5 + 0.5 * sin((cuv.x - cuv.y) * 3.2 + tl.x * 6.0 - tl.y * 4.0 + t * 0.25);
					col = mix(col, col * (0.82 + 0.5 * tiltl) + xia(hh + 0.5) * 0.06, frame * fxa);
					float ang4 = atan(r.y / hb.y, r.x / hb.x) / TAU;
					float cm = fract(ang4 - t * 0.14);
					float comet = exp(-(1.0 - cm) * 15.0) + exp(-cm * 220.0);
					col += vec3(1.0, 0.95, 0.78) * comet * (frame + il * 0.6) * 0.85 * fxa;
					// 金粉
					col += vec3(1.0, 0.86, 0.5) * glints(cuv + vec2(0.0, t * 0.035), 10.0, 0.16, t * 1.3) * 0.75 * fxa;
				}
				if (perfect > 0.5) {
					float hl = pow(0.5 + 0.5 * cos(atan(r.y, r.x) - t * 1.7), 22.0);
					col += vec3(1.0, 0.9, 0.62) * hl * (frame + il) * 0.9;
				}
			}
			if (boost > 0.5) {
				vec4 bm = boost_mark(r - vec2(hb.x - 37.0, -hb.y + 37.0), t, aaw);
				col = mix(col, bm.rgb, bm.a * (1.0 - dim * 0.5));
			}
			}
			acc = over(acc, vec4(col, card_a));

			// ---- 灵丹浮出卡面（神阶）：随倾斜比卡多挪一截（视差）、上下浮，底下投一块影、外沿一圈品阶光 ----
			if (is_soul) {
				float bob = sin(t * 1.7) * 6.0;
				vec2 sc = vec2(0.0, -36.0) + vec2(tilt.x * 34.0, -34.0 + bob + tilt.y * 24.0);
				float ssz = 244.0 * (1.2 + 0.025 * sin(t * 1.7 + 0.7));
				// 只在浮出来那张图（连同它的影子、外沿光）的范围里采样：不然整块网格每个像素都多采七次图
				vec2 brel = abs(r - sc - vec2(5.0, 15.0));
				if (brel.x < ssz * 0.5 + 16.0 && brel.y < ssz * 0.5 + 24.0) {
				vec4 so = icon_at(r, sc, ssz);
				float ssh = icon_at(r, sc + vec2(10.0, 30.0 - bob * 0.5), ssz * 0.95).a;
				acc.rgb = mix(acc.rgb, acc.rgb * 0.2, ssh * 0.55 * card_a);
				float dil = max(max(icon_at(r, sc + vec2(6.0, 0.0), ssz).a, icon_at(r, sc - vec2(6.0, 0.0), ssz).a),
						max(icon_at(r, sc + vec2(0.0, 6.0), ssz).a, icon_at(r, sc - vec2(0.0, 6.0), ssz).a));
				float rimg = clamp(dil - so.a, 0.0, 1.0) * (0.75 + 0.25 * pulse) * (1.0 - dim * 0.7);
				acc = over(acc, vec4(mix(ca, vec3(1.0), 0.45), rimg));
				so.rgb += hsv(fract(t * 0.08 + (r.x + r.y) * 0.0018), 0.5, 1.0) * 0.07 * fx;
				// 彩光从浮出来的灵丹上扫过去（低透明，别把画盖掉）
				vec2 su = (r - sc) / ssz;
				float sws = (su.x * 0.9 - su.y * 0.55) - (tilt.x * 1.2) - (fract(t * 0.13 + 0.4) * 2.6 - 1.3);
				vec3 rbs = hsv(fract(su.x * 0.6 + su.y * 0.4 + t * 0.06 + tilt.x * 0.8), 0.6, 1.0);
				so.rgb = mix(so.rgb, 1.0 - (1.0 - so.rgb) * (1.0 - rbs * 0.6), exp(-sws * sws * 14.0) * 0.45 * fx);
				acc = over(acc, so);
				}
			}

			acc.rgb = mix(acc.rgb, vec3(1.0), clamp(sheen, 0.0, 1.0) * card_a);
			acc.rgb = mix(acc.rgb, acc.rgb * 0.32 + vec3(luma(acc.rgb)) * 0.08, clamp(dim, 0.0, 1.0));
			acc = dslv_apply(acc, card_a);
			COLOR = acc * vc;
		}
	}
}
