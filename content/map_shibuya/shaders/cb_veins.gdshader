// 涩谷 Boss 身上的「晶脉」：叠在模型上的一层（material_overlay 的 next_pass），按模型自己的坐标算沃罗诺伊格子，格子边 = 裂纹。
// k 0~1：裂纹从细到粗、从核心那头往全身爬（暴走时一半、击败碎裂前铺满）；硬边：纹里黄白芯、外面珊瑚（2026-12-15 跟新特效的热色走），纹外什么都不加。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_back;
#include "res://shaders/city/hb_cap.gdshaderinc"

uniform vec4 core : source_color = vec4(1.0, 0.96, 0.76, 1.0);
uniform vec4 vein : source_color = vec4(1.0, 0.34, 0.30, 1.0);
uniform float k = 0.0;
uniform float scale = 0.035;     // 格子大小（模型自身单位里的；巨像骨骼是厘米级）
uniform vec3 origin = vec3(0.0, 120.0, 0.0);   // 从哪儿往外爬（核心位置，模型坐标）
uniform float reach = 400.0;     // k = 1 时爬多远（模型坐标）
uniform float t = 0.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

vec3 h33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

void fragment() {
	if (k <= 0.001) {
		discard;
	}
	float front = length(lp - origin) / reach;
	if (front > k) {
		discard;
	}
	vec3 p = lp * scale;
	vec3 i = floor(p);
	vec3 f = fract(p);
	float d1 = 9.0;
	float d2 = 9.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 o = h33(i + g);
				float d = length(g + o - f);
				if (d < d1) {
					d2 = d1;
					d1 = d;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	float e = d2 - d1;
	float w = 0.05 + 0.1 * clamp(k - front, 0.0, 1.0);
	if (e > w) {
		discard;
	}
	float pulse = 0.85 + 0.15 * sin(t * 9.0 + front * 12.0);
	ALBEDO = (e < w * 0.4 ? core.rgb : vein.rgb) * pulse;
	HB_CAP_GLOW
}
