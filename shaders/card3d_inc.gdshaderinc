// 立体卡（2026-12-02，scripts/inherit/card3d.gd）各层共用：朝向、灯、一套哑光的着色。
// 整张卡不吃场景里的灯（unshaded）：灯在这里自己算、钉在镜头上，桌面 / 网页两档渲染器出来一个样。
// 卡的本地坐标：x 向右、y 朝外（正面）、z 向下（卡顶 = −z）。v_tx / v_ty / v_tz = 这三根轴在镜头空间里的方向（各层的 vertex() 里填）。
// 颜色按屏幕色写，出口 to_out() 桌面渲染器再转线性（网页那一档引擎自己转）。
//
// 质感定调（同一天第二版）：第一版是「真材实料」——金属吃灯箱的反光、清漆高光、掐丝珐琅、金砂。
//   用户看过：「卡片的3D感是有了，但是整个画面的渲染太实了，有点油腻，我不需要这么强的效果，画面要干净 整洁一点」，
//   另外棱上的高光比一个像素还小，卡一晃就一粒粒乱跳（「卡片渲染一闪闪的」）。
//   所以现在一律哑光：颜色就是底色，只随朝向有一点很缓的明暗，金线上一层很宽很淡的光泽。没有环境反光、没有尖的高光。
//   立体感靠的是分层、视差、鼓出来的轮廓和影子，不靠反光。
//   第三版：品阶的流光加回来了（card_flow，见下）——那是他要的；反光 / 闪粉 / 浮尘仍然不要。

uniform vec3 tier_a = vec3(1.0, 0.76, 0.18);
uniform vec3 tier_b = vec3(1.0, 0.34, 0.12);
uniform vec3 metal_col = vec3(1.0, 0.76, 0.36);
uniform float t = 0.0;
uniform float dim = 0.0;
uniform float alpha = 1.0;
uniform float hot = 0.0;
uniform float locked = 0.0;
uniform float depth_k = 1.0;          // 0 = 压成一张平卡，1 = 全立体（侧过去时收扁、亮相时弹起来）
uniform vec2 light_xy = vec2(0.0);    // 主灯跟着指针挪多少（−1..1）
uniform float flow = 0.0;             // 品阶的流光给多少（0 = 没有：凡阶、未得的卡）
uniform float flow_tier = 0.0;        // 哪一阶的流光（1 灵 / 2 玄 / 3 天 / 4 神 / 5 帝）

varying vec3 v_tx;
varying vec3 v_ty;
varying vec3 v_tz;

vec3 to_out(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

vec3 key_dir() {
	return normalize(vec3(-0.44 + light_xy.x * 0.8, 0.6 - light_xy.y * 0.8, 0.66));
}

// 一小块面的颜色：base = 底色，sheen = 带多少光泽（金线 1，别的 0），n / v = 镜头空间里的法线 / 朝镜头的方向。
// 明暗只有两成上下（半兰伯特），光泽是很宽的一片、最多亮两成：不会有一粒粒的高光。
vec3 card_shade(vec3 base, float sheen, vec3 n, vec3 v) {
	vec3 l = key_dir();
	float wrap = dot(n, l) * 0.5 + 0.5;
	vec3 c = base * (0.74 + 0.34 * wrap);
	float sh = pow(max(dot(n, normalize(l + v)), 0.0), 6.0);
	return c + base * sheen * sh * 0.22;
}

float sd_rbox(vec2 p, vec2 b, float r) {
	vec2 d = abs(p) - b + r;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - r;
}

// 一道鼓边的截面：两头平滑地收到 0
float bump(float x, float a, float b) {
	float s = clamp((x - a) / (b - a), 0.0, 1.0);
	return 0.5 - 0.5 * cos(s * 6.2831853);
}

float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

// 神阶的「霞光」色带：金 → 霞粉 → 淡紫 → 一线青 → 金（不走整圈彩虹，和老卡面 inherit_card.gdshader 的 xia 一样）
vec3 xia(float h) {
	h = fract(h) * 4.0;
	vec3 c0 = vec3(1.0, 0.84, 0.46);
	vec3 o = mix(c0, vec3(1.0, 0.6, 0.52), smoothstep(0.0, 1.0, h));
	o = mix(o, vec3(0.8, 0.64, 1.0), smoothstep(1.0, 2.0, h));
	o = mix(o, vec3(0.58, 0.94, 0.95), smoothstep(2.0, 3.0, h));
	return mix(o, c0, smoothstep(3.0, 4.0, h));
}

// 帝阶的「棱彩」色带（2026-12-07，和老卡面 inherit_card.gdshader 的 prism 一样）：冰青 → 藤紫 → 绯 → 香槟 → 冰青，饱和度压得很低
vec3 prism(float h) {
	h = fract(h) * 4.0;
	vec3 c0 = vec3(0.58, 0.87, 1.0);
	vec3 o = mix(c0, vec3(0.75, 0.69, 1.0), smoothstep(0.0, 1.0, h));
	o = mix(o, vec3(1.0, 0.68, 0.85), smoothstep(1.0, 2.0, h));
	o = mix(o, vec3(1.0, 0.89, 0.66), smoothstep(2.0, 3.0, h));
	return mix(o, c0, smoothstep(3.0, 4.0, h));
}

// 品阶的流光（加到颜色上）。同一天第三版：第二版把反光 / 闪粉拿掉时连这个一起拿了，
//   用户：「卡片打开后，之前的shader流光效果怎么没了，可以加回去吗」——照老 2D 卡面（inherit_card.gdshader）那几样搬回来：
//   灵 = 一道玉色光带隔三秒多扫过；玄 = 斜的箔带 + 一道宽亮带，跟着卡的朝向走；天 = 彩光随位置和朝向流动 + 一道宽彩光扫过；
//   神 = 鎏金霞光：两层绸一样的光慢慢淌过去 + 一道利落的高光隔几秒斜着扫过（白金芯、金晕、两侧一线霞粉 / 青）。
//   只搬了连续的光带；老卡面上一粒粒的闪点 / 菱格 / 绕框的光点没搬（那些就是「一闪一闪」）。
// q = 这一点在卡面上的位置（卡宽 = 1，卡心为原点，y 向下），tl = 朝镜头的方向在卡面里的分量（卡一歪光跟着走），
// face = 这一点算多少「底」（卡框 / 画窗 1；灵丹和小件给小一点：光从上面走过去，但别把画和字盖了）。
// 各层用的是同一套卡面坐标，所以一道光是连着扫过卡框、灵丹、名牌的。
vec3 card_flow(vec2 q, vec2 tl, float face) {
	if (flow < 0.003) {
		return vec3(0.0);
	}
	vec2 c = q + vec2(0.5, 0.75);
	vec3 o = vec3(0.0);
	// 四个品阶的光都顺着同一个方向走：s 从卡的左上往右下增大（光带是一道「\」斜线，从左往右扫）。
	// 第一遍照老卡面搬时神 / 天是反着斜的，用户：「神品卡的流光方式跟其它的朝向不一样，一并调整」。
	float s = c.x * 0.85 + c.y * 0.37;
	if (flow_tier < 1.5) {
		float d = s - (fract(t * 0.29) * 2.6 - 0.5);
		float band = exp(-d * d * 70.0) * 0.36 + exp(-(d + 0.1) * (d + 0.1) * 500.0) * 0.5;
		o = mix(tier_a, vec3(1.0), 0.55) * band * (0.4 + 0.6 * face);
	} else if (flow_tier < 2.5) {
		float fb = smoothstep(0.4, 1.0, sin(s * 20.0 + tl.x * 18.0 - tl.y * 12.0 - t * 0.3));
		float br = s - 0.72 - tl.x * 2.4 + tl.y * 1.4 - sin(t * 0.4) * 0.25;
		o = mix(tier_b, vec3(1.0), 0.55) * (fb * 0.14 * face + exp(-br * br * 9.0) * 0.3 * (0.4 + 0.6 * face));
	} else if (flow_tier < 3.5) {
		float h = s - tl.x * 1.1 + tl.y * 0.8 - t * 0.035;
		vec3 rb = mix(vec3(1.0), 0.5 + 0.5 * cos(6.2831853 * (h + vec3(0.0, 0.33, 0.67))), 0.62);
		float sw = s - tl.x * 1.6 + tl.y * 1.1 - (fract(t * 0.16) * 2.6 - 0.5);
		o = rb * (0.1 * face + exp(-sw * sw * 22.0) * 0.36);
	} else if (flow_tier > 4.5) {
		// 帝（2026-12-07）：白金上的一层珠光——一片很宽的光带随朝向挪、自己三十秒漂一个来回，带里的色相在棱彩里缓缓走。
		// 没有高光芯、没有细带、没有闪点（哑光）；颜色是「偏色」不是「加亮」（减掉棱彩的平均色），白卡框上不会冲成一片白
		float pb = s - 0.72 - tl.x * 1.6 + tl.y * 1.0 - sin(t * 0.21) * 0.35;
		float pearl = exp(-pb * pb * 5.0);
		vec3 pt = prism(s * 0.5 - tl.x * 0.6 + tl.y * 0.4 - t * 0.012);
		o = ((pt - vec3(0.84, 0.8, 0.88)) * 0.5 + vec3(0.025)) * pearl * face;
	} else {
		float hh = s * 0.65 - tl.x * 0.8 + tl.y * 0.5 - t * 0.03;
		// 绸光：两层宽而柔的光带慢慢淌过去，被很缓的波轻轻推歪（推狠了、收细了就成了闪电裂纹，卡上不要那个）
		vec2 wn = vec2(sin(c.y * 2.3 + t * 0.21), sin(c.x * 1.9 - t * 0.17)) * 0.5;
		float f1 = sin(s * 5.4 + wn.x * 3.2 - tl.x * 6.0 + tl.y * 4.0 - t * 0.42);
		float f2 = sin(s * 3.5 + wn.y * 3.6 - tl.x * 4.5 + tl.y * 3.0 - t * 0.3 + 1.7);
		float silk = pow(max(f1, 0.0), 6.0) * 0.5 + pow(max(f2, 0.0), 8.0) * 0.36;
		o = (mix(vec3(1.0, 0.84, 0.48), xia(hh + 0.2), 0.3) * silk * 0.36 + xia(hh) * 0.06) * face;
		// 高光扫过
		float sw = s - tl.x * 1.5 + tl.y * 1.0 - (fract(t * 0.19 + 0.35) * 3.4 - 1.0);
		o += vec3(1.0, 0.97, 0.88) * exp(-sw * sw * 1100.0) * 0.62 + vec3(1.0, 0.82, 0.45) * exp(-sw * sw * 22.0) * 0.2 * (0.5 + 0.5 * face);
		o += (vec3(1.0, 0.55, 0.6) * exp(-(sw + 0.055) * (sw + 0.055) * 420.0) * 0.18 + vec3(0.5, 0.95, 1.0) * exp(-(sw - 0.055) * (sw - 0.055) * 420.0) * 0.14) * face;
	}
	return o * flow;
}

// 收尾：未得的压成墨影、压暗、亮一下
vec3 card_finish(vec3 c) {
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(lum) * vec3(0.42, 0.44, 0.54), locked * 0.86);
	c += vec3(1.0, 0.93, 0.78) * hot * 0.22;
	return c * (1.0 - dim);
}
