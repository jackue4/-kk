shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 立体卡 · 浮在卡面上的小件（2026-12-02，scripts/inherit/card3d.gd），每件一张面片，kind 选画什么：
//   0 名牌：深色的牌、一圈细金线，名字是淡金色的字
//   1 品阶章：本阶颜色的圆片、一圈细金线，正中深色的品阶字
//   2 觉醒珠：一粒菱形；on = 1 是本阶的亮色，0 是只剩一圈细线的空位
//   3 圆章（本命「命」）：朱砂圆片 + 细金线 + 字
//   4 份数牌：深色小牌 + 细金线 + 字
// 字从一张小视口画的字图 ink_tex 里取（cell = 哪一块，只用它的透明度当「字的形状」）。
// 都是哑光的平面件（第二版：原来是黑漆 / 切面宝石 / 烫金字，各吃各的高光——用户嫌「太实、油腻」）：
//   只有那圈细金线微微鼓起一点，随朝向有很缓的明暗。立体感靠它们真的浮在卡面前面（有视差）。

#include "res://shaders/card3d_inc.gdshaderinc"

uniform int kind = 0;
uniform vec2 size = vec2(0.84, 0.2);          // 这张面片多大（卡宽 = 1）
uniform sampler2D ink_tex : filter_linear, repeat_disable;
uniform vec4 cell = vec4(0.0, 0.0, 1.0, 0.5);
uniform vec3 base_col = vec3(0.05, 0.04, 0.06);
uniform float on = 1.0;
uniform vec2 at = vec2(0.0);                  // 这张面片的中心在卡面上的哪儿（流光要用同一套卡面坐标）

void vertex() {
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

// 字图没有多级缩小图：卡小的时候一个像素盖住字图里好几个像素，只取一点会走样（卡一晃字边就闪）——按像素盖住的范围取四点平均
float ink(vec2 uv) {
	uv = clamp(uv, vec2(0.0), vec2(1.0));
	vec2 c = cell.xy + uv * cell.zw;
	vec2 fw = (abs(dFdx(c)) + abs(dFdy(c))) * 0.25;
	return (texture(ink_tex, c + vec2(fw.x, fw.y)).a + texture(ink_tex, c + vec2(-fw.x, fw.y)).a
			+ texture(ink_tex, c + vec2(fw.x, -fw.y)).a + texture(ink_tex, c + vec2(-fw.x, -fw.y)).a) * 0.25;
}

// x = 那圈金线的高度，y = 是不是金线，z = 字，w = 到外沿的距离（负 = 里面）
vec4 part_f(vec2 uv, float w) {
	vec2 p = (uv - 0.5) * size;
	float rr = size.x * 0.5;
	float lw = (kind == 0) ? 0.013 : 0.011;      // 金线多宽（卡宽 = 1）
	float sd = 0.0;
	float tm = 0.0;
	if (kind == 0 || kind == 4) {
		sd = sd_rbox(p, size * 0.5 - 0.003, (kind == 0) ? 0.03 : size.y * 0.5 - 0.003);
		tm = ink(uv);
	} else if (kind == 2) {
		sd = ((abs(p.x) + abs(p.y)) / rr - 1.0) * rr * 0.7;
	} else {
		sd = length(p) - rr;
		tm = ink(p / (rr * ((kind == 1) ? 1.2 : 1.3)) * 0.5 + 0.5);
	}
	float line = smoothstep(-lw - w, -lw + w, sd);      // 金线和底色的交界抹 w 宽（不小于大半个像素）
	return vec4(bump(sd, -lw, -0.001), line, tm * (1.0 - line), sd);
}

// 只要那圈金线的高度（求法线时在旁边多取两点用；不查字图：ink() 里有屏幕导数，只能在 fragment 的主路径上调一次）
float part_h(vec2 uv) {
	vec2 p = (uv - 0.5) * size;
	float rr = size.x * 0.5;
	float lw = (kind == 0) ? 0.013 : 0.011;
	float sd = 0.0;
	if (kind == 0 || kind == 4) {
		sd = sd_rbox(p, size * 0.5 - 0.003, (kind == 0) ? 0.03 : size.y * 0.5 - 0.003);
	} else if (kind == 2) {
		sd = ((abs(p.x) + abs(p.y)) / rr - 1.0) * rr * 0.7;
	} else {
		sd = length(p) - rr;
	}
	return bump(sd, -lw, -0.001);
}

void fragment() {
	float px = max(fwidth(UV.x) * size.x, fwidth(UV.y) * size.y);
	vec4 f = part_f(UV, max(0.001, px * 0.75));
	float st = max(0.002, px * 1.3);
	vec2 e = vec2(st) / size;
	float hx = part_h(UV + vec2(e.x, 0.0));
	float hy = part_h(UV + vec2(0.0, e.y));
	vec2 gr = vec2(hx - f.x, hy - f.x) / st * 0.01 * (0.3 + 0.7 * depth_k);
	vec3 n = normalize(normalize(v_tx) * -gr.x + normalize(v_tz) * -gr.y + normalize(v_ty));
	vec3 v = normalize(-VERTEX);
	vec3 fill;
	vec3 txt;
	if (kind == 1) {
		// 品阶章：本阶的颜色（压一点，别太艳），字是深色
		fill = mix(tier_a, tier_b, 0.25) * 0.8;
		txt = vec3(0.1, 0.07, 0.07);
		if (flow_tier > 4.5) {
			// 帝（2026-12-07）：卡框是珠光白，浅色的章压不住——章底墨青、字是霜白（和老卡面的帝阶章一样）
			fill = vec3(0.07, 0.08, 0.135);
			txt = vec3(0.92, 0.94, 1.0);
		}
	} else if (kind == 2) {
		fill = mix(vec3(0.05, 0.05, 0.07), mix(tier_a, vec3(1.0), 0.25), on);
		if (flow_tier > 4.5) {
			// 帝：白金底上暗珠像「亮着」、白珠不显——空位是浅凹的银灰，亮了的填一颗棱彩（四颗 = 棱彩的四个色；at.x 换成第几颗）
			vec3 pk = prism(at.x * 2.7778 + 0.405);
			fill = mix(vec3(0.62, 0.64, 0.7), pk * pk, on);
		}
		txt = fill;
	} else if (kind == 3) {
		fill = base_col;
		txt = vec3(1.0, 0.93, 0.8);
	} else {
		fill = mix(vec3(0.05, 0.045, 0.06), base_col, 0.5);
		txt = mix(metal_col, vec3(1.0, 0.95, 0.84), 0.6);
	}
	vec3 col = card_shade(mix(fill, txt, f.z), 0.0, n, v);
	col = mix(col, card_shade(metal_col * 0.94, 1.0, n, v), f.y);
	// 流光从小件上走过去（给得轻：字要看得清）
	col += card_flow(at + (UV - 0.5) * size, vec2(dot(v, normalize(v_tx)), dot(v, normalize(v_tz))), 0.3) * 0.7;
	float aa = max(fwidth(f.w), 0.0004);
	ALBEDO = to_out(card_finish(col));
	ALPHA = (1.0 - smoothstep(-aa, aa, f.w)) * alpha;
}
