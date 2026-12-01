shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// 图鉴古卷 · 案头上不会弯的那几样（2026-11-30，scripts/inherit/codex_book.gd），mode：
//   0 = 檀木书案：木纹（查噪声贴图，不现算）、漆面上灯的一片柔光、书压在案上的一圈影
//   1 = 书的封皮：靛青织锦（暗纹菱格）+ 沿边一道金线
//   2 = 书口（一叠纸的侧面）：米黄 + 细细的纸层线；顶点按中缝的弧把这一叠削出来（hh = 这一叠多高）
//   4 = 金属小件
//   5 = 案头小物（笔杆 / 砚台 / 印泥盒 / 玉印）：tint 当底色，gloss / spec_k = 高光多尖多亮
// 书签丝带要透明边，单放在 codex_tab.gdshader（这里一写 ALPHA 整个材质就进透明那一趟了）。
// 灯怎么照见 codex_bend.gdshaderinc。

#include "res://shaders/codex_bend.gdshaderinc"

uniform int mode = 0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float hh = 0.3;
uniform float side = 1.0;
uniform vec2 book_half = vec2(3.2, 2.15);
uniform vec3 tint = vec3(1.0);
uniform float gloss = 24.0;
uniform float spec_k = 0.3;

varying vec3 v_wp;
varying vec3 v_wn;
varying vec3 v_lp;

void vertex() {
	v_lp = VERTEX;
	if (mode == 2) {
		// 书口：模型里 y = 0..1（这一叠从底到顶），x = 离书脊多远
		float e = exp(-abs(VERTEX.x) / GUT);
		VERTEX.y = VERTEX.y * hh * (1.0 - e);
		VERTEX.x *= side;
	}
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = (MODEL_MATRIX * vec4(NORMAL * vec3(mode == 2 ? side : 1.0, 1.0, 1.0), 0.0)).xyz;
}

float sd_box(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}

void fragment() {
	vec3 n = normalize(v_wn);
	if (!FRONT_FACING && mode != 2) {
		n = -n;      // 书口那几面的法线是照着摆的（镜像过，正反面不作数）
	}
	vec3 lit = codex_lit(v_wp, n, TIME);
	vec3 c;
	if (mode == 0) {
		// 木纹：顺着 x 拉长的两层噪声 + 几道深色的年轮线
		float g1 = texture(noise_tex, v_wp.xz * vec2(0.035, 0.42) + vec2(0.13, 0.57)).r;
		float g2 = texture(noise_tex, v_wp.xz * vec2(0.11, 1.9)).r;
		float ring = smoothstep(0.42, 0.5, abs(fract(v_wp.z * 0.55 + g1 * 2.2) - 0.5));
		float grain = g1 * 0.65 + g2 * 0.35;
		c = mix(vec3(0.15, 0.062, 0.038), vec3(0.36, 0.17, 0.085), grain);
		c *= 1.0 - 0.3 * ring;
		// 书压在案上的影：贴着书最浓，往右下（背着灯）拖出去
		float d = sd_box(v_wp.xz - vec2(0.3, 0.26), book_half);
		lit *= 1.0 - 0.72 * (1.0 - smoothstep(-0.1, 1.05, d));
		// 漆面：灯的一片柔光
		float sp = codex_spec(v_wp, n, CAMERA_POSITION_WORLD, 14.0);
		c = c * lit + vec3(1.0, 0.82, 0.58) * sp * 0.2 * (0.5 + grain);
		// 远处收进暗里
		c *= 1.0 - 0.75 * smoothstep(6.0, 16.0, length(v_wp.xz * vec2(0.8, 1.25)));
	} else if (mode == 1) {
		vec2 q = v_wp.xz * 5.0;
		vec2 dq = abs(fract(vec2(q.x + q.y, q.x - q.y) * 0.5) - 0.5);
		float weave = smoothstep(0.38, 0.5, max(dq.x, dq.y));
		c = mix(vec3(0.07, 0.105, 0.19), vec3(0.11, 0.17, 0.28), weave * 0.6);
		// 沿边金线
		float d = sd_box(v_wp.xz, book_half);
		float line = 1.0 - smoothstep(0.012, 0.022, abs(d + 0.07));
		float sp = codex_spec(v_wp, n, CAMERA_POSITION_WORLD, 30.0);
		c = mix(c, vec3(0.82, 0.62, 0.27), line) * lit + vec3(1.0, 0.85, 0.55) * sp * (0.12 + 0.6 * line);
	} else if (mode == 2) {
		float layer = 0.5 + 0.5 * sin(v_lp.y * hh * 520.0);
		float nz = texture(noise_tex, vec2(v_wp.x * 0.7 + v_wp.z * 0.7, v_lp.y * 0.6)).r;
		c = mix(vec3(0.63, 0.52, 0.35), vec3(0.86, 0.77, 0.58), layer * 0.55 + nz * 0.45);
		c *= 0.62 + 0.38 * smoothstep(0.0, 0.5, v_lp.y);
		c *= lit;
	} else if (mode == 5) {
		float sp = codex_spec(v_wp, n, CAMERA_POSITION_WORLD, gloss);
		c = tint * min(lit, vec3(1.15)) + vec3(1.0, 0.92, 0.76) * sp * spec_k;
	} else {
		float sp = codex_spec(v_wp, n, CAMERA_POSITION_WORLD, 24.0);
		c = vec3(0.78, 0.58, 0.24) * lit + vec3(1.0, 0.9, 0.62) * sp * 0.8;
	}
	if (mode != 5) {
		c *= tint;
	}
	ALBEDO = to_out(c);
}
