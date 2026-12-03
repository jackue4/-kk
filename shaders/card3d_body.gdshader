shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 立体卡 · 卡身（2026-12-02，scripts/inherit/card3d.gd）：一张面片上画两样东西——
//   卡框：一块素净的哑光色面（本阶的深色），外沿和画窗口沿各一道细金线、里面再一道发丝细的衬线。没有花纹、没有反光。
//   画窗：不是一张画，是往卡里「陷进去」的一个小世界——镜头的视线穿过窗口往里走，按远近分层取景（视差）：
//         口沿的内壁（卡框真有厚度）→ 近处的云气 → 两重山 → 天和日月的晕。卡一歪，近的走得快、远的几乎不动。
//   最上面按品阶走一层流光（card_flow：灵 / 玄 / 天 / 神各一样，凡阶没有）。
// 灵丹本体、名牌、品阶章是另外几层面片（真的浮在卡面前面），见 card3d_subject / card3d_part。
// depth_k = 0 时所有的层收回卡面（一张平卡），亮相时弹开、侧过去时收扁。
// 第二版（同一天）：第一版的卡框是掐丝珐琅 + 金属反光 + 金砂，画窗里还有星云 / 星点 / 玻璃反光 / 箔光——
//   用户：「太实了，有点油腻……画面要干净 整洁一点」、「卡片渲染一闪闪的」。都拿掉了，见 card3d_inc.gdshaderinc 的说明。

#include "res://shaders/card3d_inc.gdshaderinc"

uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 enamel_col = vec3(0.5, 0.08, 0.05);      // 卡框的底色
uniform vec3 sky_top = vec3(0.16, 0.05, 0.04);
uniform vec3 sky_hor = vec3(1.0, 0.62, 0.2);
uniform vec3 sun_col = vec3(1.0, 0.93, 0.7);
uniform vec3 mist_col = vec3(1.0, 0.8, 0.5);
uniform vec3 peak_col = vec3(0.28, 0.09, 0.05);
uniform float rays = 0.0;             // 日月放出来的几道很淡的光（高阶）
uniform float seed = 0.0;

const vec2 CARD = vec2(0.5, 0.75);
const float RO = 0.06;
const vec2 WC = vec2(0.0, -0.1);      // 画窗的中心 / 半宽半高（卡宽 = 1）
const vec2 WH = vec2(0.395, 0.5);
const float RW = 0.035;
const float DW = 0.06;                // 口沿内壁多深
const float RELIEF = 0.012;           // 金线鼓起来多高（卡宽的比例）：很浅，只是一点起伏

void vertex() {
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

// 卡框的高度（只有两道金线微微鼓起）；line = 是不是金线。w = 金线和底色的交界抹多宽（不小于大半个像素：小卡上硬切的话细金线会一跳一跳）
float frame_h(vec2 q, float w, out float line) {
	float so = sd_rbox(q, CARD, RO);
	float sw = sd_rbox(q - WC, WH, RW);
	line = max(smoothstep(-0.0245 - w, -0.0245 + w, so), 1.0 - smoothstep(0.0215 - w, 0.0215 + w, sw));
	return max(bump(so, -0.026, -0.001), bump(sw, -0.001, 0.023));
}

// 画窗里的小世界：q = 窗口这一点（卡面坐标），slope = 视线每往里走 1 在卡面上偏多少
vec3 world(vec2 q, vec2 slope) {
	float dk = depth_k;
	// 天（最远）：上深下亮，日月在灵丹背后只留一团晕（把丹的轮廓托出来）和几道很淡的光
	vec2 ps = q + slope * 2.2 * dk - WC;
	float g = smoothstep(-0.62, 0.42, ps.y);
	vec3 col = mix(sky_top, sky_hor * 0.85, pow(g, 2.0));
	vec2 sd = ps - vec2(0.0, -0.13);
	float sl = length(sd);
	float ray = texture(cloud_tex, vec2(atan(sd.y, sd.x) * 0.32 + t * 0.004, 0.31 + seed)).r;
	col += sun_col * (exp(-sl * 3.6) * 0.5 + ray * ray * exp(-sl * 2.6) * rays * 0.7);
	// 远山
	vec2 pf = q + slope * 1.15 * dk - WC;
	float rf = texture(cloud_tex, vec2(pf.x * 0.33 + 0.17 + seed, 0.62)).r;
	float yf = 0.2 - rf * 0.32;
	vec3 cf = mix(mix(peak_col, sky_hor, 0.5), mist_col, smoothstep(0.0, 0.34, pf.y - yf) * 0.5);
	col = mix(col, cf, smoothstep(0.0, 0.008, pf.y - yf));
	// 近一重山：两边高、中间低（给灵丹让出天来）
	vec2 pm = q + slope * 0.62 * dk - WC;
	float rm = texture(cloud_tex, vec2(pm.x * 0.45 + 0.61 + seed * 1.3, 0.87)).r;
	float ym = 0.36 - rm * 0.36 * (0.35 + 2.3 * abs(pm.x));
	vec3 cm = mix(mix(peak_col, sky_hor, 0.12), mist_col, smoothstep(0.06, 0.44, pm.y - ym) * 0.5);
	col = mix(col, cm, smoothstep(0.0, 0.006, pm.y - ym));
	// 近处的云气（只在底下那一带，慢慢横着飘）
	vec2 pn = q + slope * 0.3 * dk - WC;
	float cn = texture(cloud_tex, pn * vec2(0.5, 1.3) + vec2(t * 0.01, seed)).r;
	float ma = smoothstep(0.5, 0.85, cn * 0.7 + (pn.y - 0.2) * 1.5);
	col = mix(col, mist_col * 0.82, ma * 0.75);
	return col;
}

void fragment() {
	vec2 q = (UV - 0.5) * vec2(1.0, 1.5);
	float so = sd_rbox(q, CARD, RO);
	float aa = max(fwidth(so), 0.0005);
	float px = max(fwidth(q.x), fwidth(q.y));      // 一个像素合卡面多宽（卡宽 = 1）
	vec3 tx = normalize(v_tx);
	vec3 ty = normalize(v_ty);
	vec3 tz = normalize(v_tz);
	vec3 v = normalize(-VERTEX);
	vec3 vt = vec3(dot(v, tx), dot(v, tz), dot(v, ty));
	vec2 slope = -vt.xy / max(vt.z, 0.3);
	float sw = sd_rbox(q - WC, WH, RW);
	vec3 c_win = vec3(0.0);
	vec3 c_frm = vec3(0.0);
	if (sw < aa) {
		vec2 rel = q - WC;
		vec2 dw = vec2(1000.0);
		if (slope.x > 0.0001) {
			dw.x = (WH.x - rel.x) / slope.x;
		} else if (slope.x < -0.0001) {
			dw.x = (-WH.x - rel.x) / slope.x;
		}
		if (slope.y > 0.0001) {
			dw.y = (WH.y - rel.y) / slope.y;
		} else if (slope.y < -0.0001) {
			dw.y = (-WH.y - rel.y) / slope.y;
		}
		float d_wall = min(dw.x, dw.y);
		float dwk = DW * depth_k;
		c_win = world(q, slope);
		// 口沿投在里面的影：四周压一圈，上沿底下再暗一道（光从左上来）
		c_win *= mix(0.6, 1.0, smoothstep(0.0, 0.1, -sw));
		c_win *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.16, rel.y + WH.y)) * depth_k;
		// 口沿的内壁：卡框的底色，朝里的那一面，越往里越暗。和窗里的景之间抹一个像素的软边（硬切的话那条线在卡晃动时一跳一跳）
		float wk = 1.0 - smoothstep(-1.0, 1.0, (d_wall - dwk) / max(fwidth(d_wall), 0.0005));
		if (wk > 0.001) {
			vec3 wn = (dw.x < dw.y) ? tx * -sign(slope.x) : tz * -sign(slope.y);
			vec3 c_wall = card_shade(enamel_col * 0.62, 0.0, normalize(wn + ty * 0.3), v) * (1.0 - 0.45 * clamp(d_wall / max(dwk, 0.0001), 0.0, 1.0));
			c_win = mix(c_win, c_wall, wk);
		}
	}
	if (sw > -aa) {
		float line;
		float l1;
		// 求法线的步子不小于一个多像素：比像素还细的起伏不进法线
		float e = max(0.003, px * 1.3);
		float lw = max(0.0015, px * 0.75);
		float h0 = frame_h(q, lw, line);
		float hx = frame_h(q + vec2(e, 0.0), lw, l1);
		float hy = frame_h(q + vec2(0.0, e), lw, l1);
		vec2 gr = vec2(hx - h0, hy - h0) / e * RELIEF * (0.25 + 0.75 * depth_k);
		vec3 n = normalize(tx * -gr.x + tz * -gr.y + ty);
		// 底色：上面略亮、下面略深的一块素面
		vec3 fill = enamel_col * (1.06 - 0.16 * (q.y + 0.75) / 1.5);
		// 一道发丝细的衬线（在两道金线之间，颜色只比底色亮一点）
		float hair = 1.0 - smoothstep(0.0, 0.002 + px, abs(so + 0.052));
		hair = max(hair, (1.0 - smoothstep(0.0, 0.002 + px, abs(sw - 0.045))) * step(sw, 0.2));
		fill = mix(fill, mix(fill, metal_col, 0.5), hair * 0.55);
		c_frm = mix(card_shade(fill, 0.0, n, v), card_shade(metal_col * 0.94, 1.0, n, v), line);
	}
	vec3 col = mix(c_win, c_frm, smoothstep(-aa, aa, sw));
	// 品阶的流光（见 card3d_inc 的 card_flow）
	col += card_flow(q, vt.xy, 1.0);
	ALBEDO = to_out(card_finish(col));
	ALPHA = (1.0 - smoothstep(-aa, aa, so)) * alpha;
}
