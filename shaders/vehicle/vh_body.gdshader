// VH-01 载具：玩家开的车（车身和轮子，贴图来自 miniw_assets）。两段式卡通光 + 一点硬高光；换涂装 = 有颜色的地方转色相；氮气描边 / 现身扫描也在这里
shader_type spatial;
#define CEL_SOFT 0.0
#define CEL_CAST 0.0      // 不吃投影：硬阴影落在车身曲面上是满身细条纹；在不在楼影里由脚本问了灌 shade
#define CEL_RIM 0.30
#define CEL_SPEC 0.35
#define CEL_SPEC_SIZE 0.010
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform sampler2D tex : filter_linear_mipmap_anisotropic;
uniform float hue = 0.0;            // 转多少（0~1 = 一圈）；0 = 原色
uniform float boost = 0.0;          // 氮气：轮廓上一圈能量
uniform vec3 boost_col = vec3(0.25, 0.75, 1.0);
uniform float appear = 1.0;         // 现身 0 → 1，从下往上扫
uniform float tall = 1.4;           // 车多高（扫描用）
uniform vec3 scan_col = vec3(0.35, 0.85, 1.0);
uniform float shade = 0.0;          // 整辆车在阴影里几成
uniform float rough = 0.05;         // 描线记号（cel_ink 只描粗糙度 < 0.1 的）
varying vec3 lp;

vec3 enc(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c * 0.92;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

vec3 hue_turn(vec3 c, float h) {
	float a = h * 6.2831853;
	vec3 k = vec3(0.57735);
	return clamp(c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a)), 0.0, 1.0);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	if (hue > 0.001) {
		c = hue_turn(c, hue);
	}
	vec3 e = vec3(0.0);
	if (appear < 0.999) {
		float edge = appear * 1.25 - lp.y / tall;
		if (edge < 0.0) {
			discard;
		}
		e += scan_col * (1.0 - smoothstep(0.0, 0.22, edge)) * 2.2;
	}
	float fr = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	e += boost_col * boost * smoothstep(0.45, 0.95, fr) * 1.6;
	c *= mix(vec3(1.0), vec3(0.60, 0.64, 0.82), shade);
	ALBEDO = enc(c);
	EMISSION = enc(e);
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
