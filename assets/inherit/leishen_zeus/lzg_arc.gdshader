// 细密的分叉电弧（lz_grand.arc）：一张绕轴朝镜头的面片，节点原点 = a、−Z = 朝 b。一根主干 + 两根伴线 + 几根岔出去的须，一拍二地重折。
// 替掉漫画风那种粗折线带子：线芯只有几厘米，靠数量和分叉出气势。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float len = 6.0;
uniform float wid = 1.0;         // 面片半宽（米）= 折得最远到哪
uniform float lw = 0.035;        // 主干半粗（米）
uniform float t = 0.0;
uniform float k = 0.0;           // 0 → 1 这一道的一生
uniform float seed = 0.0;
uniform float pin = 1.0;         // 1 = 两头都钉住；0 = 梢上散开

void vertex() {
	vec3 a = MODEL_MATRIX[3].xyz;
	vec3 dir = -normalize(MODEL_MATRIX[2].xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 side = cross(dir, cam - (a + dir * len * 0.5));
	float sl = length(side);
	side = sl > 0.0001 ? side / sl : vec3(1.0, 0.0, 0.0);
	vec3 wp = a + dir * len * UV.y + side * (UV.x * 2.0 - 1.0) * wid;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

float path(float ym, float sd, float amp) {
	float o = (nc_zig(ym * 0.75 / max(wid, 0.2), sd) - 0.5) * 1.15;
	o += (nc_zig(ym * 2.3 / max(wid, 0.2), sd + 31.0) - 0.5) * 0.5;
	o += (nc_zig(ym * 6.1 / max(wid, 0.2), sd + 57.0) - 0.5) * 0.17;
	return o * wid * amp;
}

void fragment() {
	float xm = (UV.x * 2.0 - 1.0) * wid;
	float ym = UV.y * len;
	float fr = floor(t * 14.0) + floor(seed * 100.0);
	float e0 = smoothstep(0.0, min(0.9 * wid, len * 0.3), ym);
	float e1 = mix(1.0, smoothstep(0.0, min(0.9 * wid, len * 0.3), len - ym), pin);
	float env = e0 * e1;
	float st = 0.02 * wid + 0.004;
	float core = 0.0;
	float glow = 0.0;
	float side_ = 0.0;
	for (int i = 0; i < 3; i++) {
		float sd = fr * 3.0 + float(i) * 17.0;
		float amp = env * (i == 0 ? 0.75 : 1.0);
		float p0 = path(ym, sd, amp);
		float sl = (path(ym + st, sd, amp) - p0) / st;
		float d = abs(xm - p0) / sqrt(1.0 + sl * sl);
		float w = lw * (i == 0 ? 1.0 : 0.45);
		float on = i == 0 ? 1.0 : step(0.35, nc_hash(sd + 2.0));
		float c = (1.0 - smoothstep(w * 0.7, w * 1.15, d)) * on;
		if (i == 0) {
			core = c;
		} else {
			side_ = max(side_, c);
		}
		glow += exp(-d / (w * 3.2)) * on * (i == 0 ? 0.8 : 0.35);
	}
	// 岔出去的须：从主干上一点往外斜着长
	for (int i = 0; i < 4; i++) {
		float s2 = fr * 5.0 + float(i) * 7.3;
		float y0 = (0.1 + 0.75 * nc_hash(s2)) * len;
		float fl = (0.5 + 0.9 * nc_hash(s2 + 1.0)) * wid;
		float u = (ym - y0) / fl;
		if (u > 0.0 && u < 1.0) {
			float dirs = nc_hash(s2 + 2.0) > 0.5 ? 1.0 : -1.0;
			float b0 = path(y0, fr * 3.0, env * 0.75);
			float px = b0 + dirs * u * fl * 0.75 + (nc_zig(u * 5.0, s2) - 0.5) * 0.28 * wid * u;
			float d = abs(xm - px) * 0.75;
			float w = lw * 0.5 * (1.0 - u);
			side_ = max(side_, 1.0 - smoothstep(w * 0.6, w * 1.2 + 0.002, d));
			glow += exp(-d / (lw * 2.0)) * 0.3 * (1.0 - u);
		}
	}
	float life = 1.0 - smoothstep(0.45, 1.0, k);
	float flick = step(0.12, nc_hash(fr + 0.5));
	float cov = max(core, side_ * 0.9) * life * flick;
	vec3 col = mix(mix(c_light.rgb, c_acc.rgb, step(0.6, nc_hash(seed * 9.0 + 3.0)) * 0.6), vec3(1.0), core * 0.85) * cov;
	float cut = 1.0 - smoothstep(0.82, 1.0, abs(UV.x * 2.0 - 1.0));
	col += (c_body.rgb * 0.75 + c_acc.rgb * 0.25) * min(glow, 1.2) * 0.7 * life * flick * (1.0 - cov);
	ALBEDO = col * cut;
	ALPHA = clamp(cov * cut, 0.0, 1.0);
}
