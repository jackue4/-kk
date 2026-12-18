shader_type spatial;
// DK 通用场景破坏 · GPU 碎块（scripts/destruct_kit/dk_debris.gd）。一个实例一块碎块，CPU 只在飞出来那一刻写一次 12 个数，
// 之后整个飞行（抛物线 → 落地弹一下 → 躺平 → 缩没）全在这里按时间算，CPU 每帧零开销（涩谷老做法每帧每块 set_instance_transform）。
// 12 个数借实例变换的位置放（节点在原点、不转：MODEL_MATRIX 第 c 列第 r 行 = 第 r × 4 + c 个数）：
//   p0.xyz t0 | v0.xyz 大小 | 寿命 落地高 颜色(r×65536 + g×256 + b) 种子（负 = 玻璃片）
render_mode skip_vertex_transform, cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform float t_now = 0.0;
uniform float grav = 24.0;
uniform bool srgb_in = true;

varying vec3 v_col;
varying float v_glass;

vec3 h3(float s) {
	return fract(sin(vec3(s * 12.9898, s * 78.233 + 1.7, s * 37.719 + 4.3)) * 43758.5453);
}

vec3 rot(vec3 v, vec3 ax, float c, float s) {
	return v * c + cross(ax, v) * s + ax * dot(ax, v) * (1.0 - c);
}

void vertex() {
	mat4 M = MODEL_MATRIX;
	vec3 p0 = vec3(M[0][0], M[1][0], M[2][0]);
	float t0 = M[3][0];
	vec3 v0 = vec3(M[0][1], M[1][1], M[2][1]);
	float size = M[3][1];
	float life = M[0][2];
	float fy = M[1][2];
	float colc = M[2][2];
	float seed = M[3][2];
	float t = t_now - t0;
	v_col = vec3(0.0);
	v_glass = 0.0;
	if (t < 0.0 || t > life || size <= 0.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float g = grav;
		float dy = max(p0.y - fy, 0.0);
		float t1 = (v0.y + sqrt(v0.y * v0.y + 2.0 * g * dy)) / g;
		vec3 p;
		float tr = t;
		if (t < t1) {
			p = p0 + v0 * t;
			p.y -= 0.5 * g * t * t;
		} else {
			vec3 ph = vec3(p0.x + v0.x * t1, fy, p0.z + v0.z * t1);
			float vy = (g * t1 - v0.y) * 0.3;
			vec2 vh = v0.xz * 0.35;
			float t2 = 2.0 * vy / g;
			float tb = t - t1;
			if (tb < t2) {
				p = ph + vec3(vh.x * tb, vy * tb - 0.5 * g * tb * tb, vh.y * tb);
			} else {
				p = ph + vec3(vh.x * t2, 0.0, vh.y * t2);
				tr = t1 + t2;
			}
		}
		vec3 rnd = h3(abs(seed) * 0.0013 + 0.31);
		vec3 ax = normalize(rnd - vec3(0.5) + vec3(0.001, 0.002, 0.0));
		float ang = (3.0 + 9.0 * rnd.x) * tr + rnd.z * 6.28;
		float c = cos(ang);
		float s = sin(ang);
		bool glass = seed < 0.0;
		vec3 sc = glass ? vec3(1.0, 0.12, 0.7) : vec3(1.0, 0.7 + 0.5 * rnd.y, 0.85 + 0.35 * rnd.z);
		float k = size * clamp((life - t) / 0.45, 0.0, 1.0);
		vec3 lv = rot(VERTEX * sc * k, ax, c, s);
		vec3 ln = rot(normalize(NORMAL / sc), ax, c, s);
		vec3 wp = p + lv + vec3(0.0, k * 0.35, 0.0);
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(ln, 0.0)).xyz);
		float r = floor(colc / 65536.0);
		float gg = floor((colc - r * 65536.0) / 256.0);
		float b = colc - r * 65536.0 - gg * 256.0;
		v_col = vec3(r, gg, b) / 255.0;
		v_glass = glass ? 1.0 : 0.0;
	}
}

void fragment() {
	vec3 col = v_col;
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = (srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col) * 0.35 * v_glass;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
