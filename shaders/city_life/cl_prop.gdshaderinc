// 涩谷城市生活（CL-01）· 街上的小件和车：和 co_surf 同一套贴图层，多三样 ——
// 每份实例可以换图案 / 换色（INSTANCE_CUSTOM：x y = 贴图偏移，z w = 打包的颜色）、离镜头远了自己缩没（省得整块突然消失）、迷你小道具的图集。
// SEE = 看穿版（cl_prop_see）：SEE_WHOLE 整件变网点（车，INSTANCE_CUSTOM.x 里带着几成），否则只有挡住主角的那一块变
// 顶点：COLOR = 颜色（a < 1 = 自发光份额）、UV2.x 层号：−1 纯色、−2 纯色 × 染色、0–19 表面贴图、31 黄黑警示、100 分区招牌、101 cl_tags、102 海岸招牌、103 cl_minis、104 cl_rides（资源库的车、战机、气球）
#define CEL_SOFT 0.0
#include "res://shaders/cel/cel_light.gdshaderinc"
#ifdef SEE
#include "res://shaders/city_life/cl_see.gdshaderinc"
uniform vec4 see_p = vec4(0.0, -9999.0, 0.0, 0.0);      // 主角胸口，w = 开几成
uniform float see_w = 0.0;      // 楼正透着几成
varying vec3 v_w;
varying flat float v_see;
#endif
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D signs : filter_linear_mipmap_anisotropic;
uniform sampler2D tags : filter_linear_mipmap_anisotropic;
uniform sampler2D signs2 : filter_linear_mipmap_anisotropic;
uniform sampler2D minis : filter_linear_mipmap;
uniform sampler2D rides : filter_linear_mipmap;
uniform bool srgb_in = true;
uniform float glow = 1.0;
uniform float alb = 1.0;
uniform vec3 eye = vec3(0.0);
uniform float fade_r = 0.0;        // 0 = 不缩
varying flat float v_l;
varying vec4 v_c;
void vertex() {
	v_l = UV2.x;
	v_c = COLOR;
	vec4 k = INSTANCE_CUSTOM;
#ifdef SEE
	v_see = floor(k.x * 0.5) / 20.0;
	k.x = mod(k.x, 2.0);
#endif
	if ((v_l > 100.5 && v_l < 101.5) || v_l > 103.5) {
		UV += k.xy;
	} else if (v_l < -1.5 && k.w > 0.5) {
		float g = mod(k.z, 32.0);
		v_c.rgb *= vec3((k.z - g) / 32.0, g, k.w - 1.0) / 31.0;
	}
	if (fade_r > 0.0) {
		VERTEX *= 1.0 - smoothstep(fade_r * 0.86, fade_r, distance(MODEL_MATRIX[3].xz, eye.xz));
	}
#ifdef SEE
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#endif
}
void fragment() {
#ifdef SEE
	float see = max(v_see, max(see_tube(v_w, CAMERA_POSITION_WORLD, see_p), see_wide(v_w, CAMERA_POSITION_WORLD, see_p, see_w * see_p.w)));
	if (!IN_SHADOW_PASS && see > 0.01 && see_cut(FRAGCOORD.xy, VIEWPORT_SIZE.y, see_edge(see, abs(dot(NORMAL, VIEW))))) { discard; }
#endif
	vec3 c = v_c.rgb;
	if (v_l > 103.5) {
		c *= texture(rides, UV).rgb;
	} else if (v_l > 102.5) {
		c *= texture(minis, UV).rgb;
	} else if (v_l > 101.5) {
		c *= texture(signs2, UV).rgb;
	} else if (v_l > 100.5) {
		c *= texture(tags, UV).rgb;
	} else if (v_l > 99.0) {
		c *= texture(signs, UV).rgb;
	} else if (v_l > 30.5) {
		c = mix(vec3(0.98, 0.78, 0.12), vec3(0.14, 0.14, 0.17), step(0.5, fract((UV.x + UV.y) * 1.4)));
	} else if (v_l > -0.5) {
		c *= texture(surf, vec3(UV, floor(v_l + 0.5))).rgb;
	}
#ifdef SEE
	c = mix(c, vec3(0.70, 0.97, 0.95), 0.62 * see);
#endif
	c = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	float e = v_c.a < 0.08 ? 1.15 : (1.0 - v_c.a) * glow;
	ALBEDO = c * alb * (1.0 - min(e, 1.0) * 0.6);
	EMISSION = c * e;
#ifdef SEE
	EMISSION += c * 0.35 * see;      // 在影子里也看得出那片小点
#endif
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
