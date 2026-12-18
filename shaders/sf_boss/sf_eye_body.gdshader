// SF-BOSS 旧金山 Boss「渊瞳」的身体（scripts/sf_boss/sf_eye.gd）。不受光照：自己按太阳方向切三档明暗（同关卡三渲二的调子），两档渲染器看到的是同一只眼。
// part：0 晶体 / 1 虹膜球 / 2 瞳孔。碎晶的亮度（钉着 / 蓄力 / 受击）按骨骼分不开，统一走 glow。
//   glow  晶体棱线里透出来的蓝紫光（蓄力时从外往眼心流）；  lid 闭目：眼睛压暗；  rage 0 金 → 1 红；
//   dim   万目时全身压成剪影，只剩眼睛；  melt 击败：从外圈往眼心一块块化掉。
shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://shaders/boss_kit/bk_hit.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform int part = 0;
uniform vec3 sun_dir = vec3(0.35, 0.8, 0.45);
uniform vec3 lit_col : source_color = vec3(1.0, 0.97, 1.0);
uniform vec3 shade_col : source_color = vec3(0.42, 0.36, 0.62);
uniform vec3 rim_col : source_color = vec3(0.55, 0.42, 1.0);
uniform vec3 glow_a : source_color = vec3(0.42, 0.62, 1.0);
uniform vec3 glow_b : source_color = vec3(0.92, 0.22, 0.86);
uniform float glow = 0.0;
uniform float lid = 0.0;
uniform float rage = 0.0;
uniform float dim = 0.0;
uniform float flash = 0.0;
uniform float melt = 0.0;
uniform vec3 eye_w = vec3(0.0);       // 眼心的世界坐标
uniform float t = 0.0;
uniform vec3 eye_up = vec3(0.0, 1.0, 0.0);
uniform vec3 eye_rt = vec3(1.0, 0.0, 0.0);
uniform float eye_r = 5.4;            // 眼珠半径（米）：眼睑按它收

varying vec3 v_wn;
varying vec3 v_wp;

float ih(ivec2 p) {
	uint n = uint(p.x + 4096) * 1973u + uint(p.y + 4096) * 9277u + 26699u;
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / 2147483647.0;
}

void vertex() {
	v_wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tx = texture(tex, UV);
	if (tx.a < 0.5) {
		discard;
	}
	// 贴到镜头跟前的（飞到人身后的碎晶）打网点透开，别糊住画面
	float nk = smoothstep(15.0, 7.0, length(VERTEX)) * 0.88;
	if (nk > fract(dot(floor(FRAGCOORD.xy), vec2(0.754877, 0.569840)))) {
		discard;
	}
	float ed = length(v_wp - eye_w);
	float lid_e = 1.0;
	if (part > 0) {
		// 眼睑：上下两道弧往中间合，合上就一条缝都不剩
		vec3 lq = v_wp - eye_w;
		float lx = abs(dot(lq, eye_rt)) / (eye_r * 1.5);
		lid_e = (1.0 - pow(min(lx, 1.0), 1.7)) * (1.0 - lid) * 1.12 - abs(dot(lq, eye_up)) / eye_r;
		if (lid_e < 0.0) {
			discard;
		}
	}
	ivec2 cell = ivec2(floor(UV * 72.0));
	float cn = ih(cell);
	float front = melt * 1.35 - (1.0 - clamp(ed / 30.0, 0.0, 1.0)) - cn * 0.25;
	if (melt > 0.001 && front > 0.1) {
		discard;
	}
	vec3 n = normalize(v_wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 sd = normalize(sun_dir);
	float nl = dot(n, sd);
	float nv = 1.0 - clamp(dot(n, vw), 0.0, 1.0);
	vec3 c = tx.rgb;
	if (part == 0) {
		float tone = nl > 0.18 ? 1.0 : (nl > -0.1 ? 0.5 : 0.0);
		c *= mix(shade_col, lit_col, tone);
		// 晶面的硬高光
		if (dot(n, normalize(sd + vw)) > 0.955) {
			c = mix(c, vec3(0.92, 0.95, 1.0), 0.7);
		}
		c = mix(c, c * vec3(0.10, 0.09, 0.2), dim * 0.82);
		if (nv > 0.66) {
			c += rim_col * (nv > 0.84 ? 0.75 : 0.35) * (nl < 0.25 ? 1.0 : 0.45);
		}
		// 棱线里的光：一圈圈往眼心收
		float flow = fract(ed * 0.055 + t * 0.9 + cn * 0.12);
		float band = smoothstep(0.0, 0.1, flow) * (1.0 - smoothstep(0.16, 0.42, flow));
		float lum = dot(tx.rgb, vec3(0.3, 0.5, 0.2));
		c += mix(glow_b, glow_a, smoothstep(0.25, 0.7, lum)) * glow * (0.12 + band * 0.75 + step(0.93, cn) * 0.4);
	} else {
		// 虹膜：贴图是品红底、金色放射，怒了往红里推；往中间更亮
		vec3 red = vec3(1.0, 0.02 + 0.13 * tx.g * tx.g * tx.g * tx.g, 0.10 + 0.08 * tx.b);
		c = mix(c, red, rage * 0.85);
		c *= 1.0 + 0.16 * sin(t * 2.3) + glow * 0.5;
		c = mix(c * 0.3, c, smoothstep(0.0, 0.22, lid_e));                  // 睑下压一道影
		c += rim_col * nv * nv * 0.4;
		if (part == 2) {
			c = mix(c, vec3(0.03, 0.0, 0.05), 0.2 + 0.7 * rage);
		}
	}
	if (melt > 0.001 && front > 0.0) {
		c = mix(glow_b, vec3(1.0), step(0.05, front));
	}
	// 受击（2026-12-16）：整只不提亮，轮廓边亮一点，打中的地方裂一片
	c += bh_col * pow(nv, 3.0) * flash * 0.4;
	if (bh_n > 0) {
		vec4 h = bk_hit(v_wp, n);
		c = c * (1.0 - h.a) + (part > 0 ? h.bgr : h.rgb);      // 眼珠是金的：裂纹换成冰蓝才看得清
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = clamp(c, 0.0, 1.0);
#else
	ALBEDO = c;
#endif
}
