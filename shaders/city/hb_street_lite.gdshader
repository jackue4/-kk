shader_type spatial;
#include "res://shaders/city/hb_cap.gdshaderinc"
// PF-182 弱显卡档的街道通用材质：道具、街车、树、电线、广告框（默认），高架（UNI_ELEV），碎块（UNI_DEBRIS）。
// 公式和 scripts/city/city_cel.gd 的 UNI_BODY 相同，改那边时这里要跟着改。
// 由 city_lite.gd 的 street() 拼成整份源码用，不直接挂在材质上。对图工具 _tasks/perf/pf182_air_same.gd（末尾三组「街道重写」）
// 省在三处：
//   · 三种用途各编一份。放在一份里靠 uniform 分支挑，走不到的分支照样收钱
//   · 面朝哪边直接用顶点段的朝向，不在每个像素里把整套坐标变换倒推一遍
//   · 贴图按算好的级数取，不按梯度取
#define HB_LITE
#define HB_TINTED
#include "res://shaders/city/hb_sun.gdshaderinc"
uniform sampler2DArray hb_book : filter_linear_mipmap, repeat_enable;
uniform bool hb_stock = false;
uniform vec3 tint = vec3(1.0);
uniform bool use_vcol = false;
uniform float glow_k = 12.0;
uniform float lod_far = 0.0;
uniform float lod_fade = 1.0;
varying highp vec3 v_p;
varying mediump vec3 v_n;
#ifdef UNI_DEBRIS
varying flat mediump vec2 v_c;
#endif

void vertex() {
#ifdef UNI_ELEV
	v_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
#else
	v_p = VERTEX;
	v_n = NORMAL;
#endif
#ifdef UNI_DEBRIS
	v_c = INSTANCE_CUSTOM.xy;
#endif
	if (lod_far > 0.0) {
		float dist = distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz);
		VERTEX *= clamp((lod_far - dist) / max(lod_fade, 0.001), 0.0, 1.0);
	}
}

// 一层固有色和明度偏差。墙面按面朝的方向铺，平面按水平铺，同 hb_page.gdshaderinc 的 hb_face + hb_dress
vec3 dress(mediump vec3 c, int slot, highp float rate, mediump float colour, mediump float cover) {
	if (!hb_stock) {
		return c;
	}
	mediump vec3 n = normalize(v_n);
	highp vec2 at = v_p.xz;
	highp vec2 dx = dFdx(v_p.xz);
	highp vec2 dy = dFdy(v_p.xz);
	if (abs(n.y) < 0.64) {
		mediump vec2 u = normalize(vec2(n.z + 1e-4, -n.x));
		at = vec2(dot(v_p.xz, u), -v_p.y);
		dx = vec2(dot(dx, u), dFdx(v_p.y));
		dy = vec2(dot(dy, u), dFdy(v_p.y));
	}
	highp float texels = float(textureSize(hb_book, 0).x) * rate;
	mediump vec4 dye = textureLod(hb_book, vec3(at * rate, float(slot)), 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-9) * texels * texels));
	return mix(c, mix(c * clamp(2.0 * dye.a, 0.52, 1.61), dye.rgb, colour), cover);
}

#ifdef UNI_ELEV
float h21(highp vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(highp vec2 p) {
	highp vec2 i = floor(p);
	mediump vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
#endif

void fragment() {
	ROUGHNESS = 1.0;
#ifdef UNI_DEBRIS
	mediump vec3 c = mix(COLOR.rgb, vec3(0.70, 0.84, 0.97), v_c.x * 0.75);
	ALBEDO = dress(c, v_c.x > 0.5 ? 48 : 3, 1.0 / 0.88, 0.083, 0.83);
	EMISSION = COLOR.rgb * v_c.y * 3.0 + vec3(0.45, 0.66, 0.92) * v_c.x * 0.22;
#else
#ifdef UNI_ELEV
	mediump vec3 c = COLOR.rgb;
	int slot = 10;
	highp float rate = 1.0 / 4.2;
	mediump float colour = 0.52;
	if (v_n.y > 0.5) {
		c = c.r > 0.75 ? vec3(0.82, 0.81, 0.78) : vec3(0.30, 0.29, 0.28) * (0.85 + 0.25 * vn(v_p.xz * 0.7));
		if (c.r < 0.59) {
			slot = 0;
			rate = 1.0 / 3.5;
			colour = 0.64;
		}
	} else if (v_n.y < -0.5) {
		c *= 0.85;
		slot = 2;
	} else {
		highp float u = abs(v_n.x) > abs(v_n.z) ? v_p.z : v_p.x;
		mediump float j = abs(fract(u * (1.0 / 11.0)) - 0.5) * 11.0;
		c *= 1.0 - 0.35 * (1.0 - smoothstep(0.03, 0.07 + fwidth(u), 5.5 - j));
		mediump float streak = vn(vec2(fract(u * (1.0 / 512.0)) * 870.4, 0.0)) * vn(vec2(u * 0.37, 3.0));
		c *= 1.0 - 0.07 * step(0.45, streak);
		c *= 0.97 + 0.04 * step(0.5, vn(vec2(u, v_p.y) * 0.2));
	}
	ALBEDO = dress(c, slot, rate, colour, 0.96);
#else
	mediump vec3 c = tint;
	mediump float e = 0.0;
	if (use_vcol) {
		c *= COLOR.rgb;
		e = 1.0 - COLOR.a;
	}
	int slot = (c.r > c.b * 1.32 && c.r > c.g * 1.37) ? 44 : (c.g > c.r * 1.18 && c.g > c.b * 0.88 ? 43 : 54);
	if (c.r > c.g * 1.12 && c.g > c.b * 1.17 && c.r < 0.7) {
		slot = 32;
	}
	if (c.r > 0.59 && abs(c.r - c.b) < 0.081) {
		slot = 11;
	}
	c = dress(c, slot, 1.0 / 1.55, 0.052, (1.0 - smoothstep(0.002, 0.18, e)) * 0.891);
	ALBEDO = c;
	EMISSION = c * (e * glow_k);
#endif
#endif
	HB_CAP
}
