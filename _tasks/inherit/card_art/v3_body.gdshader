shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 学院立体卡 · 卡身（2026-12-23 试验版）：相框是一扇有厚度的窗，窗里五层景各在自己的深度上——
//   视线穿过窗口往里走，到每一层的平面取一次图：卡一歪，近的走得快、天边几乎不动，和真摆了五张景片一样。
// 只有一张面片、一次绘制；立绘投在相框和景片上的影也在这里算（各落在各自的深度上，所以影子会「断开」，这最能说明里面是空的）。

#include "res://shaders/card3d_inc.gdshaderinc"

uniform sampler2D sky_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D far_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D mark_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D near_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D frame_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D relief_tex : filter_linear, repeat_disable;
uniform vec3 wall_hi = vec3(0.6, 0.8, 1.0);      // 窗口内壁：靠外 / 靠里
uniform vec3 wall_lo = vec3(0.1, 0.25, 0.7);
uniform vec3 shade_col = vec3(0.1, 0.2, 0.5);    // 影子的颜色（本阶的深色，不用黑）
uniform vec3 sub = vec3(0.0, -0.19, 1.06);       // 立绘面片的中心和边长
uniform float lift = 0.22;                       // 立绘离卡面多高（影子错开多少）
uniform float cam_d = 3.2;                       // 镜头离卡多远（卡宽 = 1）：正对着看时各层刚好拼成平面那张图
uniform float foil = 0.0;                        // 相框随朝向变色（神 / 帝）

const float DW = 0.12;
const vec2 LAY = vec2(1.7, 2.2);

void vertex() {
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

vec2 at_depth(vec2 q, vec2 slope, float d) {
	d *= depth_k;
	return (q + slope * d) / (1.0 + d / cam_d);
}
vec2 luv(vec2 p) { return p / LAY + 0.5; }
vec2 fuv(vec2 p) { return p / vec2(1.0, 1.5) + 0.5; }
float frame_a(vec2 p, float lod) {
	vec2 u = fuv(p);
	return max(textureLod(frame_tex, clamp(u, vec2(0.0), vec2(1.0)), lod).a, step(0.499, max(abs(u.x - 0.5), abs(u.y - 0.5))));
}
float sub_shadow(vec2 p, vec2 off) {
	vec2 uv = (p + off - sub.xy) / sub.z + 0.5;
	return texture(relief_tex, uv).a * step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
}

void fragment() {
	vec2 q = (UV - 0.5) * vec2(1.0, 1.5);
	vec3 tx = normalize(v_tx);
	vec3 ty = normalize(v_ty);
	vec3 tz = normalize(v_tz);
	vec3 v = normalize(-VERTEX);
	vec3 vt = vec3(dot(v, tx), dot(v, tz), dot(v, ty));
	vec2 slope = -vt.xy / max(vt.z, 0.28);
	vec3 l = key_dir();
	vec3 lt = vec3(dot(l, tx), dot(l, tz), dot(l, ty));
	vec2 lo = lt.xy / max(lt.z, 0.4);                  // 往光那边走多少

	vec4 fr = texture(frame_tex, UV);
	vec3 col = vec3(0.0);
	if (fr.a < 0.995) {
		// 五层景：远 → 近
		col = texture(sky_tex, luv(at_depth(q, slope, 1.25))).rgb;
		vec2 pc = at_depth(q, slope, 0.8) + vec2(sin(t * 0.13) * 0.018, 0.0);
		vec4 c = texture(cloud_tex, luv(pc));
		col = mix(col, c.rgb, c.a);
		c = texture(far_tex, luv(at_depth(q, slope, 0.5)));
		col = mix(col, c.rgb, c.a);
		vec2 pm = q + slope * 0.27 * depth_k;
		c = texture(mark_tex, luv(at_depth(q, slope, 0.27)));
		col = mix(col, c.rgb, c.a);
		// 立绘的影落在中景那一层
		float s1 = sub_shadow(pm, lo * (lift + 0.27) * depth_k * 0.8);
		col = mix(col, col * shade_col * 1.5, s1 * s1 * 0.42 * depth_k);
		c = texture(near_tex, luv(at_depth(q, slope, 0.1)));
		col = mix(col, c.rgb, c.a);
		// 窗沿投进来的影：窗口越往里越暗，光从左上来
		float fs = frame_a(q + slope * 0.16 * depth_k + lo * 0.1 * depth_k, 4.6);
		col = mix(col, col * shade_col * 1.35, fs * 0.62 * depth_k);
		// 窗口的内壁：把相框的轮廓往里推 DW
		float hit = -1.0;
		for (int i = 1; i <= 8; i++) {
			float s = float(i) / 8.0;
			if (frame_a(q + slope * DW * depth_k * s, 0.0) > 0.5) {
				hit = s;
				break;
			}
		}
		if (hit > 0.0) {
			col = mix(wall_hi, wall_lo, hit) * (0.94 + 0.12 * lt.z);
		}
		col += card_flow(q, vt.xy, 0.7) * 0.55;
	}
	// 相框：哑光，随朝向有一点明暗；高阶的框颜色跟着朝向流动
	vec3 f = fr.rgb;
	float so = sd_rbox(q, vec2(0.5, 0.75), 0.086);
	float tiltk = clamp(vt.x * -lt.x * 0.7 + lt.z, 0.0, 1.2);
	f *= 0.9 + 0.12 * tiltk;
	f *= mix(1.0, 0.9, smoothstep(-0.007, 0.0, so));
	if (foil > 0.003) {
		float hh = (q.x * 0.5 + q.y * 0.34) - vt.x * 1.3 + vt.y * 0.9;
		vec3 pr = flow_tier > 4.5 ? prism(hh * 0.9) : mix(vec3(1.0, 0.86, 0.5), vec3(1.0, 0.98, 0.84), 0.5 + 0.5 * sin(hh * 9.0));
		f = mix(f, f * (0.35 + 0.85 * pr), foil * smoothstep(-0.034, -0.03, so));
	}
	f += card_flow(q, vt.xy, 1.0) * 0.4 * smoothstep(0.35, 0.36, q.y);
	float s0 = sub_shadow(q, lo * lift * depth_k);
	f = mix(f, f * mix(shade_col, vec3(1.0), 0.32), s0 * s0 * 0.7 * depth_k);
	col = mix(col, f, fr.a);
	ALBEDO = to_out(card_finish(col));
	float aa = max(fwidth(so), 0.0005);
	ALPHA = (1.0 - smoothstep(-aa, aa * 0.2, so)) * alpha;
}
