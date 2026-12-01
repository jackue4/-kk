shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 图鉴古卷 · 品阶书签（2026-11-30，scripts/inherit/codex_book.gd）：一条丝带压在书页底下、从书的左边探出来。
// 贴图 = 2D 小视口里画的五条（底色 + 金边 + 题字 + 已得数；codex_page_art.gd 的 tabs），cell = 哪一条；
// sel = 现在翻到的那一卷（更亮、探出来更多）；丝的经纬细纹 + 一道顺着丝带的柔光。灯怎么照见 codex_bend.gdshaderinc。

#include "res://shaders/codex_bend.gdshaderinc"

uniform sampler2D tex : filter_linear, repeat_disable;
uniform vec4 cell = vec4(0.0, 0.0, 1.0, 1.0);
uniform float sel = 0.0;
uniform float hot = 0.0;

varying vec3 v_wp;
varying vec3 v_wn;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(v_wn);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec4 tc = texture(tex, cell.xy + clamp(UV, vec2(0.004), vec2(0.996)) * cell.zw);
	vec3 c = tc.rgb / max(tc.a, 0.004);
	c *= 0.94 + 0.06 * sin(UV.y * 150.0);
	vec3 lit = codex_lit(v_wp, n, TIME);
	float sheen = exp(-pow((UV.y - 0.36 + (UV.x - 0.5) * 0.12) * 4.2, 2.0));
	c = c * (lit * (0.72 + 0.34 * sel + 0.2 * hot) + 0.05) + vec3(1.0, 0.92, 0.78) * sheen * (0.04 + 0.1 * sel + 0.1 * hot);
	// 压在书页底下的那一头暗下去
	c *= 0.55 + 0.45 * smoothstep(1.0, 0.72, UV.x);
	ALBEDO = to_out(c);
	ALPHA = tc.a;
}
