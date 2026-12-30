shader_type spatial;
// DK-02 旧金山 · DK 体素四边形（挨过打的 8 米块换成 1 米体素画）。外墙 / 屋顶照完整楼网格（sf_bldg.gdshaderinc）的画法：
// 平涂墙色 + 3.6 米一间 / 3.4 米一层的白框窗、四坡顶的坡面（檐口以上）红瓦；室内浅暖灰、断面混凝土灰带碎茬。
// 哪栋楼：面往里退半米那一格 → 块索引 dk_tidx（64 米一块）→ 块池大图 dk_atlas 里的 u16 部件号 → 部件表 dk_ptab
// （scripts/destruct_kit/dk_src_sf.gd 文件头写了三张图的格式）
render_mode skip_vertex_transform, cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"
#include "res://shaders/destruct_kit/dk_quad.gdshaderinc"

uniform bool srgb_in = true;
uniform sampler2D dk_tidx : filter_nearest;
uniform sampler2D dk_atlas : filter_nearest;
uniform sampler2D dk_ptab : filter_nearest;
uniform ivec2 dk_r0 = ivec2(0);
uniform ivec2 dk_tn = ivec2(1);
uniform vec3 glass = vec3(0.36, 0.49, 0.65);
uniform vec3 frame = vec3(0.89, 0.885, 0.86);

void vertex() {
	DK_QUAD_VERTEX
}

int u16_lo(vec4 t) {
	return int(round(t.r * 255.0)) | (int(round(t.g * 255.0)) << 8);
}

int u16_hi(vec4 t) {
	return int(round(t.b * 255.0)) | (int(round(t.a * 255.0)) << 8);
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

int part_at(vec3 q) {
	ivec2 px = ivec2(floor(q.xz)) - dk_r0;
	ivec2 tl = clamp(px >> ivec2(6), ivec2(0), dk_tn - 1);
	int slot = u16_lo(texelFetch(dk_tidx, tl, 0)) - 1;
	if (slot < 0) {
		return 0;
	}
	ivec2 ap = ivec2((slot & 63) * 64, (slot >> 6) * 64) + (px & ivec2(63));
	return u16_lo(texelFetch(dk_atlas, ap, 0));
}

vec3 window_wall(vec3 col, vec2 m, float ky) {
	float bx = fract(m.x / 3.6);
	float fl = (m.y - 1.0) / 3.4;
	float by = fract(fl);
	vec2 aa = fwidth(vec2(m.x / 3.6, fl)) * 1.2;
	float wx = smoothstep(0.30 - aa.x, 0.30, bx) * (1.0 - smoothstep(0.70, 0.70 + aa.x, bx));
	float wy = smoothstep(0.25 - aa.y, 0.25, by) * (1.0 - smoothstep(0.80, 0.80 + aa.y, by));
	float fx = smoothstep(0.26 - aa.x, 0.26, bx) * (1.0 - smoothstep(0.74, 0.74 + aa.x, bx));
	float fy = smoothstep(0.21 - aa.y, 0.21, by) * (1.0 - smoothstep(0.84, 0.84 + aa.y, by));
	float ok = step(0.0, fl) * step(fl, ky - 0.6);
	col = mix(col, frame, fx * fy * ok);
	vec3 gl = mix(glass, glass * 1.3 + vec3(0.06, 0.08, 0.10), step(0.56, by));
	return mix(col, gl, wx * wy * ok);
}

void fragment() {
	if (DK_FALL_CLIP) {
		discard;
	}
	vec3 q = dk_wp - dk_n * 0.5;
	int part = part_at(q);
	vec4 t0 = texelFetch(dk_ptab, ivec2((part * 2) & 255, (part * 2) >> 8), 0);
	vec4 t1 = texelFetch(dk_ptab, ivec2((part * 2 + 1) & 255, (part * 2 + 1) >> 8), 0);
	vec3 wall = t0.rgb;
	int kind = int(round(t0.a * 255.0));
	float base = float(u16_lo(t1)) * 0.25 - 64.0;
	float ky = float(u16_hi(t1)) * 0.25;
	vec3 roof = kind == 2 ? vec3(0.80, 0.38, 0.25) : (kind == 0 ? vec3(0.78, 0.77, 0.74) : vec3(0.84, 0.84, 0.82));
	vec3 col;
	if (dk_kind == 0) {
		float hy = dk_wp.y - base;
		if (kind == 2 && hy > ky + 0.05) {
			// 坡顶台阶的竖面：瓦色压暗一点
			col = roof * 0.86;
		} else {
			vec2 m = vec2(abs(dk_n.x) > 0.5 ? dk_wp.z : dk_wp.x, hy);
			col = window_wall(wall, m, ky);
		}
	} else if (dk_kind == 1) {
		col = roof;
		if (kind == 2) {
			col *= 0.92 + 0.08 * step(0.5, fract((dk_wp.x + dk_wp.z) * 1.6));
		}
	} else if (dk_kind == 2) {
		// 室内：地面（朝上）深一点、天花（朝下）最亮、隔墙暖灰；每层颜色略跳一点
		float fl2 = floor((dk_wp.y - base - 1.0) / 3.4);
		vec3 iw = mix(vec3(0.90, 0.86, 0.80), vec3(0.84, 0.86, 0.82), step(0.5, hash3(vec3(fl2, float(part), 1.0))));
		col = dk_n.y > 0.5 ? vec3(0.60, 0.53, 0.47) : (dk_n.y < -0.5 ? vec3(0.94, 0.93, 0.90) : iw);
	} else {
		// 断面：混凝土灰，碎茬一块块深浅 + 偶尔一截锈色钢筋；外墙色的一圈薄皮混进来一点
		vec3 c = floor(q * 2.0);
		float h = hash3(c);
		col = mix(vec3(0.68, 0.66, 0.62), vec3(0.52, 0.51, 0.49), step(0.62, h));
		col = mix(col, wall * 0.9, step(0.88, hash3(c + 5.0)));
		col = mix(col, vec3(0.58, 0.36, 0.26), step(0.965, hash3(c + 17.0)));
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
