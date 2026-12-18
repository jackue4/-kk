// 涩谷 Boss 的晶体（晶刺 / 界钉 / 晶矢 / 登场那块）：深靛紫的玻璃体，底下烧着热光往上窜，棱上一道亮边，尖是黄白的。
// 网格 cb_fx.gd 的 crystal()：平面法线，UV.x 横过这个面 0~1、UV.y 底 → 尖。row = 1：一排晶刺的 MultiMesh，
// INSTANCE_CUSTOM = (第几秒顶出来, 停多久, 随机数, 高)：顶出 / 停 / 碎掉全在这里按 t 算，脚本每根只写一次。
shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_back, shadows_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float t = 0.0;
uniform float glow = 0.0;       // 白热（刚顶出来 / 快炸了）
uniform float cut = 0.0;        // 0 → 1 从上往下碎掉
uniform float heat = 0.6;       // 底下的火烧到多高
uniform float row = 0.0;
uniform float seed = 0.0;

varying float v_glow;
varying float v_cut;
varying float v_sd;
varying vec3 v_on;

void vertex() {
	v_glow = glow;
	v_cut = cut;
	v_sd = seed;
	v_on = NORMAL;
	if (row > 0.5) {
		float age = t - INSTANCE_CUSTOM.x;
		float u = clamp(age / 0.11, 0.0, 1.0);
		float g = u < 1.0 ? u * (1.0 + 0.35 * sin(u * 3.14159)) : 1.0 + 0.12 * exp(-(age - 0.11) * 14.0) * cos((age - 0.11) * 38.0);
		VERTEX.y *= g;
		VERTEX.xz *= mix(0.5, 1.0, u);
		if (age < 0.0) {
			VERTEX = vec3(0.0, -50.0, 0.0);
		}
		v_glow = max(1.0 - age * 3.2, 0.0);
		v_cut = clamp((age - 0.11 - INSTANCE_CUSTOM.y) / 0.38, 0.0, 1.0);
		v_sd = INSTANCE_CUSTOM.z * 10.0;
		if (v_cut >= 1.0) {
			VERTEX = vec3(0.0, -50.0, 0.0);
		}
	}
}

void fragment() {
	float y = UV.y;
	float x = UV.x;
	// 碎：一块块（按面 + 高度分格）先后没，边上烧一圈黄
	float cell = cb_h2(vec2(floor(y * 7.0) + v_sd * 3.0, floor(x * 2.0) + dot(floor(v_on * 5.0), vec3(1.0, 3.0, 7.0))));
	float ck = cell * 0.55 + (1.0 - y) * 0.45;
	if (v_cut > 0.0 && ck < v_cut * 1.02) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float lit = wn.y * 0.35 + wn.x * 0.45 + 0.45;
	// 玻璃体：三档，亮面带一点品红
	vec3 c = mix(p_ind * 0.55, p_ind * 1.3, cb_st(0.35, lit));
	c = mix(c, mix(p_ind, p_vio, 0.75) * 1.1, cb_st(0.66, lit));
	// 里面的折光：斜着的条纹，随视角错开
	float f = texture(nz_b, vec2(y * 0.55 + ndv * 0.35 + v_sd, x * 0.16 + y * 0.10 + v_sd * 1.7)).r;
	c = mix(c, mix(p_vio, p_mag, 0.25), cb_st(0.62, f) * 0.80);
	c = mix(c, p_ind * 0.35, cb_st(0.40, 0.62 - f) * 0.7);
	// 底下烧上来的热：火舌形往上收
	float fl = texture(nz_b, vec2(x * 0.35 + v_sd, y * 0.42 - t * 0.9)).g;
	float h = heat * (1.15 + v_glow * 0.9) - y * 1.25 + (fl - 0.5) * 0.85;
	vec3 hc = cb_hot(clamp(h * 1.15 + 0.05, 0.0, 1.0));
	c = mix(c, hc * 1.1, cb_st(0.10, h));
	// 棱：两边一道亮线，越往上越亮；尖是黄白的
	float ew = 0.055 + 0.05 * y;
	float e = max(smoothstep(ew, ew * 0.4, x), smoothstep(1.0 - ew, 1.0 - ew * 0.4, x));
	c = mix(c, mix(p_lav, vec3(1.0), 0.4) * 1.1, e * mix(0.55, 1.0, y));
	c = mix(c, p_core * 1.25, cb_st(0.955 + (f - 0.5) * 0.05, y));
	// 掠射的轮廓：一圈淡紫光（代替墨描边）
	c += mix(p_vio, p_lav, 0.5) * pow(1.0 - ndv, 3.0) * 0.7;
	// 刚顶出来：整根往上提几档
	c = mix(c, mix(p_yel, p_core, cb_st(0.5, lit)) * 1.2, smoothstep(0.35, 1.0, v_glow + (f - 0.5) * 0.4) * 0.85);
	float be = smoothstep(v_cut * 1.02 + 0.07, v_cut * 1.02, ck) * step(0.001, v_cut);
	c = mix(c, p_yel * 1.3, be);
	ALBEDO = cb_tone(c);
}
