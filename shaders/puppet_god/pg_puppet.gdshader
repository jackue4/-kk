// 被吊起来的旧 Boss（晶渊巨像 / 渊瞳 / 烛阴）：同一套「死物」着色 —— 原来的贴图褪成冷灰瓷，浑身是金线补过的裂（金缮），
// 只有线绷着的时候（live）眼睛 / 晶体 / 裂缝才亮起来；线全断（dead = 1）= 一具褪色的空壳。
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/puppet_god/pg_near.gdshaderinc"

#include "res://shaders/boss_kit/bk_hit.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.35, 0.8, 0.45);
uniform vec3 lit : source_color = vec3(0.99, 0.96, 0.98);
uniform vec3 shd : source_color = vec3(0.50, 0.42, 0.72);
uniform vec3 tint : source_color = vec3(0.72, 0.70, 0.95);      // 这一具原来是什么颜色：瓷里透一点
uniform float keep = 0.45;                                      // 留多少原色
uniform vec3 gold : source_color = vec3(1.0, 0.78, 0.26);
uniform vec3 hot : source_color = vec3(1.0, 0.96, 0.76);
uniform float live = 0.0;        // 0 松 → 1 绷着使劲
uniform float dead = 0.0;        // 1 = 线全断了：灰下去
uniform float flash = 0.0;
uniform float t = 0.0;
uniform float cells = 7.0;       // 裂纹多密（每份 UV 几格）
uniform float burn = 0.0;
uniform float seed = 0.0;

varying vec3 v_wn;
varying float v_y;

void vertex() {
	v_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	v_wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

vec2 vh(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// 裂纹：离最近的格边多远
float vor(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			float d = length(g + vh(n + g) * 0.9 - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return d2 - d1;
}

void fragment() {
	if (pg_near(FRAGCOORD.xy, VERTEX, SCREEN_UV, VIEWPORT_SIZE)) {
		discard;
	}
	vec4 tx = texture(tex, UV);
	if (tx.a < 0.4) {
		discard;
	}
	vec2 cu = UV * cells + seed;
	float cr = vor(cu);
	float nzv = vh(floor(cu * 3.0)).x;
	float bk = nzv * 0.6 + cr * 0.4;
	if (burn > 0.001 && bk < burn * 1.05) {
		discard;
	}
	vec3 n = normalize(v_wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float nl = dot(n, normalize(sun_dir));
	float aa = fwidth(nl) + 0.004;
	float tone = 0.55 * smoothstep(-0.30 - aa, -0.30 + aa, nl) + 0.45 * smoothstep(0.10 - aa, 0.10 + aa, nl);
	float hi = max(tx.r, max(tx.g, tx.b));
	float lum = dot(tx.rgb, vec3(0.3, 0.55, 0.15));
	float sat = hi - min(tx.r, min(tx.g, tx.b));
	vec3 por = mix(vec3(0.70) * tint, vec3(1.0), smoothstep(0.02, 0.34, lum));      // 明暗留着，颜色褪掉
	vec3 base = mix(por, tx.rgb * 1.15, keep);
	base = mix(base, vec3(dot(base, vec3(0.33))) * 0.72, dead * 0.75);
	vec3 c = base * mix(shd, lit, tone);
	// 金缮
	float w = fwidth(cr);
	float ln = 1.0 - smoothstep(0.030, 0.042 + w, cr);
	float pulse = 0.5 + 0.5 * sin(t * 9.0 - v_y * 0.6);
	vec3 gc = mix(gold * mix(0.62, 1.0, tone), hot, clamp(live * (0.55 + 0.45 * pulse), 0.0, 1.0));
	c = mix(c, gc, ln * (1.0 - dead * 0.7));
	// 眼 / 晶 / 金件（原贴图里又亮又艳的地方）：绷着的时候烧起来
	float em = smoothstep(0.34, 0.5, sat) * smoothstep(0.3, 0.5, hi);
	c = mix(c, mix(gold, hot, 0.5 + 0.5 * pulse), em * live * 0.85);
	float nv = 1.0 - clamp(dot(n, vw), 0.0, 1.0);
	c = mix(c, mix(gold, hot, live), smoothstep(0.74, 0.78, nv) * (0.30 + 0.6 * live) * (1.0 - dead));
	if (burn > 0.001 && bk < burn * 1.05 + 0.06) {
		c = hot;
	}
	c += bh_col * pow(nv, 3.0) * flash * 0.4;
	if (bh_n > 0) {
		vec4 h = bk_hit((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, n);
		c = c * (1.0 - h.a) + h.rgb;
	}
	ALBEDO = c;
}
