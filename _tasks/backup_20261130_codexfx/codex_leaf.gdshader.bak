shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// 图鉴古卷 · 一张纸（2026-11-30，scripts/inherit/codex_book.gd）：正反两面各一张贴图（2D 小视口里画的那一页：做旧宣纸、版框、卡位、题字），
// 怎么弯 / 灯怎么照见 codex_bend.gdshaderinc。另加：中缝里的暗、纸边一圈旧色、正在翻的那张纸落在底下这页上的影（sh）。

#include "res://shaders/codex_bend.gdshaderinc"

uniform sampler2D front_tex : filter_linear, repeat_disable;
uniform sampler2D back_tex : filter_linear, repeat_disable;
uniform vec2 sh = vec2(0.0, 0.0);        // x = 影子盖到离书脊多远，y = 多浓（只有垫在底下的那两页用）
uniform float dim = 0.0;

varying vec3 v_wp;
varying vec3 v_wn;

void vertex() {
	vec3 n;
	vec3 q = codex_bend(VERTEX, n);
	VERTEX = q;
	v_wp = (MODEL_MATRIX * vec4(q, 1.0)).xyz;
	v_wn = (MODEL_MATRIX * vec4(n, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(v_wn);
	vec3 c;
	if (FRONT_FACING) {
		c = texture(front_tex, UV).rgb;
	} else {
		c = texture(back_tex, vec2(1.0 - UV.x, UV.y)).rgb;
		n = -n;
	}
	float s = UV.x * PAGE_W;
	vec3 lit = codex_lit(v_wp, n, TIME);
	// 纸是透光的：翻起来背着灯的那一面，灯从纸后面透过来一层暖色（不至于黑成一块板）
	vec3 lb = LAMP - v_wp;
	float through = max(dot(-n, normalize(lb)), 0.0) / (1.0 + dot(lb, lb) / 70.0);
	lit += vec3(1.0, 0.8, 0.55) * through * 1.1 + vec3(0.07, 0.06, 0.05) * sin(turn * 3.14159265);
	// 中缝：越靠书脊越暗；翻起来的那张纸不暗（它离开了书）
	float flat_k = 1.0 - sin(turn * 3.14159265);
	lit *= 1.0 - 0.5 * exp(-s / 0.2) * flat_k;
	// 正在翻的那张纸落下来的影
	lit *= 1.0 - sh.y * (1.0 - smoothstep(sh.x - 0.7, sh.x + 0.05, s));
	c *= lit;
	c *= 1.0 - dim;
	ALBEDO = to_out(c);
}
