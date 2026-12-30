shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// 学院立体卡 · 有厚度的小件（名牌 / 品阶章 / 份数 / 溢出来的云和花枝）：一张面片，图的轮廓沿视线往下推 thick 当侧面；
// 再往下到卡面投一块柔影（只落在卡上）。top = 面片离卡面多高。
#include "res://shaders/card3d_inc.gdshaderinc"
uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform vec2 at = vec2(0.0);
uniform float sub_s = 1.0;
uniform vec2 quad = vec2(1.0);       // 面片多大
uniform vec2 pic = vec2(1.0);        // 图多大（四周留出推侧面的地方）
uniform float thick = 0.03;
uniform float top = 0.08;
uniform float soft = 3.0;
uniform vec3 side_col = vec3(0.2, 0.3, 0.7);
uniform vec3 shade_col = vec3(0.05, 0.1, 0.3);
uniform float shade_k = 0.5;
uniform vec2 sway = vec2(0.0);

void vertex() {
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}
vec4 pick(vec2 p, float lod) {
	vec2 u = (p + sway) / pic + 0.5;
	vec4 c = lod < 0.0 ? texture(tex, u) : textureLod(tex, u, lod);
	c.a *= step(0.0, u.x) * step(u.x, 1.0) * step(0.0, u.y) * step(u.y, 1.0);
	return c;
}
void fragment() {
	vec2 q = (UV - 0.5) * quad;
	vec3 tx = normalize(v_tx);
	vec3 ty = normalize(v_ty);
	vec3 tz = normalize(v_tz);
	vec3 v = normalize(-VERTEX);
	vec3 vt = vec3(dot(v, tx), dot(v, tz), dot(v, ty));
	vec2 slope = -vt.xy / max(vt.z, 0.28);
	vec3 l = key_dir();
	vec2 lo = vec2(dot(l, tx), dot(l, tz)) / max(dot(l, ty), 0.4);
	vec4 c = pick(q, -1.0);
	c.rgb += card_flow(at + q, vt.xy, 0.5) * 0.45;
	// 侧面
	float sa = 0.0;
	float dep = 1.0;
	if (thick > 0.0005) {
		for (int i = 1; i <= 8; i++) {
			float s = float(i) / 8.0;
			float a = pick(q + slope * thick * depth_k * s, 0.0).a;
			if (a > sa) {
				sa = a;
				dep = min(dep, s);
			}
		}
	}
	vec3 rgb = mix(side_col * (1.0 - 0.35 * dep), c.rgb, c.a);
	float al = max(c.a, sa);
	// 影
	vec2 ps = q + slope * top * depth_k;
	float on = 1.0 - smoothstep(-0.006, 0.0, sd_rbox(at + ps, vec2(0.5, 0.75), 0.086));
	float sh = pick(ps + lo * top * depth_k * 0.8, soft).a * shade_k * on * depth_k;
	float o = al + sh * (1.0 - al);
	ALBEDO = to_out(card_finish(mix(shade_col, rgb, al / max(o, 0.001))));
	ALPHA = o * alpha;
}
