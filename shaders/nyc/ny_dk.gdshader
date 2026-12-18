shader_type spatial;
// NY-01 · DK 体素四边形（挨过打的 8 米块换成 1 米体素画）。外墙 / 屋顶照完整楼网格的画法（ny_style.gdshaderinc，窗格按同一套世界坐标对齐），
// 室内（楼板 / 隔墙 / 天花）浅暖灰、断面混凝土灰带裂纹。哪块楼的样式：面往里退半米那一格查部件栅格 dk_part（u16），再查部件表 dk_ptab：
//   第 2p 像素 R = 样式、BA = 楼脚高 u16（(高 + 64) × 4）；第 2p+1 像素 RG = 楼高 u16（× 4）
render_mode skip_vertex_transform, cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"
#include "res://shaders/nyc/ny_style.gdshaderinc"
#include "res://shaders/destruct_kit/dk_quad.gdshaderinc"

uniform bool srgb_in = true;
uniform sampler2D dk_part : filter_nearest;
uniform sampler2D dk_ptab : filter_nearest;
uniform ivec2 dk_r0 = ivec2(0);
uniform ivec2 dk_rsz = ivec2(1);

void vertex() {
	DK_QUAD_VERTEX
}

int u16_at(vec4 t, bool hi) {
	return hi ? (int(round(t.b * 255.0)) | (int(round(t.a * 255.0)) << 8)) : (int(round(t.r * 255.0)) | (int(round(t.g * 255.0)) << 8));
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void fragment() {
	if (DK_FALL_CLIP) {
		discard;
	}
	vec3 q = dk_wp - dk_n * 0.5;
	ivec2 px = clamp(ivec2(floor(q.xz)) - dk_r0, ivec2(0), dk_rsz - 1);
	int part = u16_at(texelFetch(dk_part, px, 0), false);
	vec4 t0 = texelFetch(dk_ptab, ivec2((part * 2) & 255, (part * 2) >> 8), 0);
	vec4 t1 = texelFetch(dk_ptab, ivec2((part * 2 + 1) & 255, (part * 2 + 1) >> 8), 0);
	int sty = int(round(t0.r * 255.0));
	float base = float(u16_at(t0, true)) * 0.25 - 64.0;
	float hh = float(u16_at(t1, false)) * 0.25;
	vec3 emit = vec3(0.0);
	vec3 col;
	if (dk_kind == 0) {
		vec2 m = vec2(abs(dk_n.x) > 0.5 ? dk_wp.z : dk_wp.x, dk_wp.y - base);
		col = ny_style_color(0, sty, m, hh, emit);
	} else if (dk_kind == 1) {
		col = ny_style_color(1, sty, dk_wp.xz, hh, emit);
	} else if (dk_kind == 2) {
		// 室内：地面（朝上）深一点的地毯色、天花（朝下）最亮、隔墙暖灰；每层颜色略跳一点
		float fl = floor(dk_wp.y / 3.7);
		vec3 wall = mix(vec3(0.88, 0.84, 0.78), vec3(0.80, 0.84, 0.86), step(0.5, hash3(vec3(fl, float(part), 1.0))));
		col = dk_n.y > 0.5 ? vec3(0.56, 0.52, 0.50) : (dk_n.y < -0.5 ? vec3(0.93, 0.92, 0.89) : wall);
	} else {
		// 断面：混凝土灰，1 米格里一块块深浅（碎茬）+ 偶尔一截锈色钢筋
		vec3 c = floor(q * 2.0);
		float h = hash3(c);
		col = mix(vec3(0.66, 0.64, 0.61), vec3(0.50, 0.49, 0.48), step(0.62, h));
		col = mix(col, vec3(0.58, 0.36, 0.26), step(0.965, hash3(c + 17.0)));
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
