shader_type spatial;
// DK 通用场景破坏 · GPU 烟尘团（scripts/destruct_kit/dk_debris.gd）。一团 = 一张朝镜头的方片，画成硬边的圆（二次元的烟：两档明暗、不半透明），
// 散的时候按噪声一块块「消融」掉（不做半透明渐隐：不用排序、没有叠加的过度绘制，手机上便宜）。
// 12 个数同 dk_debris：p0.xyz t0 | v0.xyz 起始大小 | 寿命 地面高 颜色 种子
render_mode skip_vertex_transform, unshaded, cull_disabled, shadows_disabled;

uniform float t_now = 0.0;
uniform bool srgb_in = true;

varying vec3 v_col;
varying float v_age;
varying float v_seed;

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
	v_age = 2.0;
	v_seed = seed;
	v_col = vec3(0.0);
	if (t < 0.0 || t > life || size <= 0.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float k = 2.4;
		vec3 c = p0 + v0 * (1.0 - exp(-k * t)) / k + vec3(0.0, 0.7 * t, 0.0);
		float a = t / life;
		float sz = size * (0.55 + 1.0 * sqrt(a));
		c.y = max(c.y, fy + sz * 0.3);
		vec3 vc = (VIEW_MATRIX * vec4(c, 1.0)).xyz;
		VERTEX = vc + vec3(VERTEX.xy * sz, 0.0);
		float r = floor(colc / 65536.0);
		float gg = floor((colc - r * 65536.0) / 256.0);
		float b = colc - r * 65536.0 - gg * 256.0;
		v_col = vec3(r, gg, b) / 255.0;
		v_age = a;
	}
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 q = UV - 0.5;
	float d = length(q) * 2.0;
	float n = vn(UV * 4.0 + vec2(v_seed * 0.37, v_seed * 0.11));
	// 边缘按噪声起伏一点（团子不是正圆），年纪大了从噪声低的地方一块块消掉
	if (d > 0.86 + 0.14 * n || n < (v_age - 0.42) * 1.9) {
		discard;
	}
	float lit = step(length(q - vec2(-0.13, -0.15)), 0.36);
	vec3 col = mix(v_col * 0.78, min(v_col * 1.12 + 0.05, vec3(1.0)), lit);
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
}
