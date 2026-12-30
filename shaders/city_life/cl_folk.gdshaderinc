// 涩谷城市生活（CL-01）· 行人 / 小动物：骨骼矩阵表做成贴图，顶点着色器里蒙皮，一种角色一次画完。
// 贴图：每行一帧，每根骨头 3 个像素（3×4 矩阵）。顶点 UV2 = (骨 1 + 骨 2 × 64, 骨 1 的权重)。INSTANCE_CUSTOM = (这一帧, 下一帧, 两帧之间几成, 亮度)
#define CEL_SOFT 0.0
#define CEL_CUT -0.10
#define CEL_CAST 0.0
#define CEL_RIM 0.22
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/cel/cel_light.gdshaderinc"
#ifdef SEE
#include "res://shaders/city_life/cl_see.gdshaderinc"
varying flat float v_see;
#endif
uniform sampler2D bones : filter_nearest, repeat_disable;
uniform sampler2D skin_t : filter_linear_mipmap;
uniform bool srgb_in = true;
uniform float alb = 1.0;
varying float v_k;
mat4 bone(int b, int f) {
	vec4 r0 = texelFetch(bones, ivec2(b * 3, f), 0);
	vec4 r1 = texelFetch(bones, ivec2(b * 3 + 1, f), 0);
	vec4 r2 = texelFetch(bones, ivec2(b * 3 + 2, f), 0);
	return transpose(mat4(r0, r1, r2, vec4(0.0, 0.0, 0.0, 1.0)));
}
void vertex() {
	int q = int(UV2.x + 0.5);
	int b0 = q % 64;
	int b1 = q / 64;
	int f0 = int(INSTANCE_CUSTOM.x + 0.5);
	int f1 = int(INSTANCE_CUSTOM.y + 0.5);
	float w = UV2.y;
	float t = INSTANCE_CUSTOM.z;
	mat4 m = (bone(b0, f0) * w + bone(b1, f0) * (1.0 - w)) * (1.0 - t) + (bone(b0, f1) * w + bone(b1, f1) * (1.0 - w)) * t;
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(m) * NORMAL);
	v_k = INSTANCE_CUSTOM.w;
#ifdef SEE
	v_see = floor(v_k * 0.5) / 20.0;      // 看穿版：亮度里带着几成
	v_k = mod(v_k, 2.0);
#endif
}
void fragment() {
#ifdef SEE
	if (!IN_SHADOW_PASS && see_cut(FRAGCOORD.xy, VIEWPORT_SIZE.y, see_edge(v_see, abs(dot(NORMAL, VIEW))))) { discard; }
#endif
	vec3 c = texture(skin_t, UV).rgb * v_k;
#ifdef SEE
	c = mix(c, vec3(0.70, 0.97, 0.95), 0.62 * v_see);
#endif
	c = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	ALBEDO = c * alb;
#ifdef SEE
	EMISSION = c * 0.35 * v_see;
#endif
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	HB_CAP
}
