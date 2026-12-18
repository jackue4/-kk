// 弹幕的拖尾（2026-12-17 照负责人给的图一重做）：头上是一柄晶亮的剑（sg_dart 画），身后一根很细的亮线，
// 线上一颗颗闪的四芒星点，靠近剑头再有几根短短的白色速度线。不要粗尾巴、不要一团光。
// MultiMesh，每颗一条弧线，全在显卡里走。网格是一条带子：UV.x 0 头 → 1 尾，UV.y 横向，VERTEX.z = 第几缕（0 = 主线，其余 = 速度线）。
// 实例：MODEL_MATRIX 三个轴 = 起点 / 控制点 / 终点（相对原点那一列），COLOR.rgb 颜色、COLOR.a 随机；INSTANCE_CUSTOM：x 出发、y 飞多久、z 粗细（米）、w 尾长（占全程）
shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform float now = 0.0;
uniform vec4 c_hot : source_color = vec4(0.90, 0.97, 1.0, 1.0);
varying float lf;
varying float rnd;
varying float strand;
varying vec3 tint;
varying float len_m;       // 这条尾巴有多少米（星点按米排）
varying float wid_m;       // 带子半宽（米）
varying float gold;        // 弹回去的那一发（INSTANCE_CUSTOM.w > 1）：粗亮的金色尾迹
vec3 bez(vec3 a, vec3 b, vec3 c, float u) { return mix(mix(a, b, u), mix(b, c, u), u); }
float h1(float x) { return fract(sin(x * 91.17 + 3.1) * 43758.5); }
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 p0 = o + MODEL_MATRIX[0].xyz;
	vec3 p1 = o + MODEL_MATRIX[1].xyz;
	vec3 p2 = o + MODEL_MATRIX[2].xyz;
	float s = (now - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	rnd = COLOR.a;
	tint = COLOR.rgb;
	strand = VERTEX.z;
	bool main_line = abs(strand) < 0.1;
	gold = step(1.0, INSTANCE_CUSTOM.w);
	float tw = INSTANCE_CUSTOM.w - gold;
	float tl = tw * (main_line ? 1.0 : 0.22);      // 速度线只在剑头后面一小截
	float hd = clamp(s, 0.0, 1.0);
	float raw = hd - UV.x * tl;
	float u = clamp(raw, 0.0, 1.0);
	vec3 c = bez(p0, p1, p2, u);
	vec3 d = bez(p0, p1, p2, min(u + 0.02, 1.0)) - bez(p0, p1, p2, max(u - 0.02, 0.0));
	d /= max(length(d), 1e-4);
	vec3 vd = normalize(c - CAMERA_POSITION_WORLD);
	vec3 sd = normalize(cross(d, vd));
	vec3 up = cross(sd, d);
	float W = INSTANCE_CUSTOM.z;
	float w;
	if (main_line) {
		w = W * mix(0.42, 0.75, gold) * mix(1.0, 0.45, clamp(UV.x, 0.0, 1.0));      // 主线：带子留宽一点给星点的光芒，亮线本身在片元里画得很细
	} else {
		float a = strand * 2.1 + rnd * 6.28;
		c += (sd * cos(a) + up * sin(a)) * W * (0.55 + 0.35 * abs(strand)) - d * W * 0.8 * abs(strand);
		w = W * 0.05;
	}
	c += sd * (UV.y - 0.5) * 2.0 * w;
	wid_m = w;
	len_m = length(p2 - p0) * tl;
	lf = step(0.0, s) * (1.0 - smoothstep(1.0, 1.0 + tl * 0.9, s));
	lf *= smoothstep(-0.005, 0.03, raw);      // 还没走到的那截尾巴不画：不然全叠在起点上烧成一团白
	if (s < 0.0 || s > 1.0 + tw) { c = vec3(0.0, -9999.0, 0.0); }
	VERTEX = (VIEW_MATRIX * vec4(c, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	if (lf <= 0.001) { discard; }
	float x = clamp(UV.x, 0.0, 1.0);
	float yy = (UV.y - 0.5) * 2.0;          // -1..1
	float y = abs(yy);
	float fade = pow(1.0 - x, 1.3);
	vec3 c = vec3(0.0);
	if (abs(strand) < 0.1) {
		// 细亮线：中间一根白芯，外面薄薄一层自己的颜色
		float ym = y * wid_m;                                   // 离中线多少米
		float core = exp(-ym * ym / mix(0.0016, 0.012, gold));
		float halo = exp(-ym / mix(0.07, 0.14, gold)) * mix(0.35, 0.8, gold);
		vec3 hc = mix(c_hot.rgb, vec3(1.0, 0.93, 0.70), gold);
		c = hc * core * (0.55 + 0.6 * smoothstep(0.4, 0.0, x)) * (1.0 + 0.6 * gold) + tint * halo;
		c *= fade;
		// 星点：沿线每隔一段一颗四芒星，大小、明暗各不相同，一闪一闪
		float sp = 1.6;                                         // 平均隔多少米
		float xm = x * len_m;
		float id = floor(xm / sp + rnd * 7.0);
		float jit = (h1(id + rnd * 13.0) - 0.5) * 0.6;
		float dx = (fract(xm / sp + rnd * 7.0) - 0.5 - jit * 0.5) * sp;
		float sz = mix(0.5, 1.2, h1(id * 1.7 + 2.0)) * (1.0 + 0.8 * gold);
		float tw = 0.55 + 0.45 * sin(now * 18.0 + id * 2.3 + rnd * 6.0);
		float arm = exp(-abs(dx) / (0.10 * sz) - ym * ym / 0.0009) + exp(-ym / (0.10 * sz) - dx * dx / 0.0009);
		float dot0 = exp(-(dx * dx + ym * ym) / (0.004 * sz));
		float st = (arm * 0.9 + dot0 * 1.4) * tw * step(0.32, h1(id + 5.0)) * smoothstep(0.02, 0.10, x) * (1.0 - smoothstep(0.70, 1.0, x));
		c += mix(hc, vec3(1.0), 0.5) * st;
	} else {
		// 速度线：剑头后面几根短的白线
		float core = exp(-y * y * 6.0);
		c = mix(tint, vec3(1.0), 0.7) * core * pow(1.0 - x, 2.0) * 0.9;
	}
	ALBEDO = c * lf;
	ALPHA = clamp(max(c.r, max(c.g, c.b)) * 0.6, 0.0, 1.0) * lf;
}
