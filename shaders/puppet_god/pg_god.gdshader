// 牵丝之神（法相 / 提线的长爪 / 真身）和莲座背光共用：资源库模型的原贴图按冷暖拆成「甲 / 金焰 / 晶」三种料重新上色，
// 两段漫画明暗 + 网点过渡 + 金边。法相和真身只差一组颜色参数。
shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/puppet_god/pg_near.gdshaderinc"

#include "res://shaders/boss_kit/bk_hit.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.35, 0.8, 0.45);
uniform float recolor = 1.0;                                     // 0 = 用原贴图颜色（莲座）
uniform vec3 arm_d : source_color = vec3(0.13, 0.07, 0.27);     // 甲：暗 / 亮
uniform vec3 arm_l : source_color = vec3(0.52, 0.38, 0.78);
uniform vec2 arm_k = vec2(0.10, 0.52);                           // 原贴图多暗算暗、多亮算亮
uniform vec3 fire_d : source_color = vec3(0.78, 0.16, 0.16);    // 金焰：根 / 中 / 尖
uniform vec3 fire_m : source_color = vec3(1.0, 0.62, 0.16);
uniform vec3 fire_h : source_color = vec3(1.0, 0.95, 0.70);
uniform vec3 gem : source_color = vec3(1.0, 0.22, 0.34);        // 眼 / 胸口的晶：被牵着是红的，线断了才变回青的
uniform vec3 gem_free : source_color = vec3(0.35, 0.92, 1.0);
uniform vec3 shd : source_color = vec3(0.46, 0.36, 0.72);
uniform vec3 rim : source_color = vec3(1.0, 0.80, 0.40);
uniform float nz = 1.0;
uniform float power = 0.0;       // 使劲：金焰烧亮
uniform float eye_glow = 1.0;
uniform float open = 1.0;
uniform float free = 0.0;
uniform float crack = 0.0;
uniform float flash = 0.0;
uniform float burn = 0.0;
uniform float veil = 0.0;        // 法相底下化进云里：从 veil_y0 往下淡成网点
uniform float veil_y0 = 0.0;
uniform float t = 0.0;

varying vec3 v_wn;
varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

vec2 vh(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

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

float dots(vec2 fc, float cell) {
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * fc / cell;
	return length(fract(q) - 0.5);
}

void fragment() {
	if (pg_near(FRAGCOORD.xy, VERTEX, SCREEN_UV, VIEWPORT_SIZE)) {
		discard;
	}
	float cell = max(VIEWPORT_SIZE.y / 170.0, 4.0);
	float dt0 = dots(FRAGCOORD.xy, cell);
	if (veil > 0.0 && dt0 > 0.74 * clamp((v_wp.y - veil_y0) / veil, 0.0, 1.0)) {
		discard;
	}
	vec4 tx = texture(tex, UV);
	float cr = vor(UV * 9.0);
	float bk = vh(floor(UV * 46.0)).x * 0.6 + cr * 0.4;
	if (burn > 0.001 && bk < burn * 1.05) {
		discard;
	}
	vec3 n = normalize(v_wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float lum = dot(tx.rgb, vec3(0.3, 0.55, 0.15));
	float warm = smoothstep(0.16, 0.34, tx.r - tx.b);
	float cool = smoothstep(0.16, 0.34, tx.b - tx.r);
	float nl = dot(n, normalize(sun_dir));
	float aa = fwidth(nl) + 0.004;
	// 两段明暗，交界处一条网点
	float edge = smoothstep(-0.12, 0.22, nl);
	float tone = 0.45 * smoothstep(-0.42 - aa, -0.42 + aa, nl) + 0.55 * step(dt0, 0.74 * edge) ;
	vec3 gc = mix(gem * 0.55, gem, smoothstep(0.2, 0.6, lum));
	gc = mix(gc, mix(gem_free * 0.6, gem_free, smoothstep(0.2, 0.6, lum)), free);
	float lit_gem = open * (0.45 + 0.55 * eye_glow);
	vec3 c;
	if (recolor > 0.5) {
		vec3 arm = mix(arm_d, arm_l, smoothstep(arm_k.x, arm_k.y, lum));
		arm *= mix(shd, vec3(1.0), tone);
		float fl = lum + 0.10 * sin(t * 3.1 + UV.y * 22.0 + UV.x * 9.0) * (0.4 + power);
		vec3 fire = mix(fire_d, fire_m, smoothstep(0.16, 0.46, fl));
		fire = mix(fire, fire_h, smoothstep(0.52, 0.78, fl + 0.22 * power));
		fire *= mix(0.80, 1.0, tone);
		c = mix(arm, fire, warm);
		c = mix(c, mix(arm_d, mix(gc, vec3(1.0), smoothstep(0.6, 0.85, lum)), lit_gem), cool);
	} else {
		// 莲座：木金 → 鎏金三段，青绸 → 红绸，红的留着
		float red = smoothstep(0.30, 0.45, tx.r - tx.g);
		vec3 g3 = mix(fire_d, fire_m, smoothstep(0.22, 0.52, lum));
		g3 = mix(g3, fire_h, smoothstep(0.62, 0.86, lum));
		vec3 silk = mix(arm_d, arm_l, smoothstep(0.35, 0.95, lum));
		c = mix(g3, silk, max(smoothstep(0.02, 0.10, tx.b - tx.r), red));
		c *= mix(shd, vec3(1.0), tone);
	}
	float nv = 1.0 - clamp(dot(n, vw), 0.0, 1.0);
	c = mix(c, mix(rim, fire_h, power), smoothstep(0.72, 0.77, nv) * smoothstep(-0.15, 0.25, nl + 0.35 * n.y) * 0.85);
	// 裂：金线从里头透出来
	if (crack > 0.01) {
		float w = fwidth(cr);
		float lim = crack * 0.055;
		float on = step(vh(floor(UV * 4.0)).y, crack * 1.2);
		float ln = (1.0 - smoothstep(lim, lim + w + 0.01, cr)) * on;
		c = mix(c, mix(fire_m, fire_h, 0.5 + 0.5 * sin(t * 5.0 + v_wp.y * 0.5)), ln);
	}
	if (burn > 0.001 && bk < burn * 1.05 + 0.06) {
		c = fire_h;
	}
	c += bh_col * pow(nv, 3.0) * flash * 0.4;
	if (bh_n > 0) {
		vec4 h = bk_hit((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, n);
		c = c * (1.0 - h.a) + h.rgb;
	}
	ALBEDO = c;
}
