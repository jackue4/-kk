// 丝线：一个 MultiMesh 一次画完（scripts/puppet_god/pg_threads.gd）。位置全在顶点里算，CPU 每帧只写两头。
// 实例：原点 = A 端；基 x = B − A；基 y = (垂多深 米, 多粗 米, 种子)；基 z = (晃多大 米, 长出来多少 0~1, 断头卷曲)；
//       COLOR = (绷 0~1, 亮 0~1, 不透明, 0 金 / 1 红)。
// 松：细、淡、慢慢晃的一道弧；绷：一瞬间拉直、变粗、白热的芯 + 金晕，带着看得见的颤。白芯外头有一道深边，亮天上也看得清。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform vec3 c_slack : source_color = vec3(1.0, 0.80, 0.36);
uniform vec3 c_core : source_color = vec3(1.0, 0.99, 0.88);
uniform vec3 c_gold : source_color = vec3(1.0, 0.70, 0.14);
uniform vec3 c_edge : source_color = vec3(0.46, 0.14, 0.10);
uniform vec3 c_red : source_color = vec3(1.0, 0.16, 0.26);
uniform float min_px = 1.9;
uniform float gain = 1.0;

varying vec4 v_c;
varying float v_len;
varying float v_seed;
varying float v_thin;

vec3 at(float x, vec3 a, vec3 ab, vec3 p1, vec3 p2, vec3 s1, vec3 s2, float taut, float ln, float tm) {
	float sd = p1.z;
	float bow = 4.0 * x * (1.0 - x);
	vec3 w = a + ab * x + vec3(0.0, -p1.x * bow, 0.0);
	float am = p2.x * bow;
	w += s1 * am * sin(tm * 1.1 + sd * 17.0 + x * 5.0) + s2 * am * sin(tm * 0.83 + sd * 31.0 + x * 7.0);
	float vb = taut * min(0.10 + ln * 0.0012, 0.30) * sin(x * 9.42478);      // 绷着的颤：驻波
	w += (s1 * sin(tm * 83.0 + sd * 9.0) + s2 * cos(tm * 71.0 + sd * 5.0)) * vb;
	float cl = p2.z * x * x;                                                  // 断头：越靠 B 端卷得越厉害
	w += (s1 * cos(x * 11.0 + tm * 6.0 + sd * 9.0) + vec3(0.0, sin(x * 11.0 + tm * 6.0 + sd * 9.0), 0.0)) * cl;
	return w;
}

void vertex() {
	vec3 a = MODEL_MATRIX[3].xyz;
	vec3 ab = MODEL_MATRIX[0].xyz;
	vec3 p1 = MODEL_MATRIX[1].xyz;
	vec3 p2 = MODEL_MATRIX[2].xyz;
	float taut = COLOR.r;
	float u = UV.y * p2.y;
	float sd = p1.z;
	float ln = max(length(ab), 0.01);
	vec3 d = ab / ln;
	vec3 s1 = normalize(cross(d, abs(d.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 s2 = cross(s1, d);
	vec3 q0 = at(u, a, ab, p1, p2, s1, s2, taut, ln, now);
	vec3 q1 = at(u + 0.02, a, ab, p1, p2, s1, s2, taut, ln, now);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 tg = normalize(q1 - q0);
	vec3 vd = cam - q0;
	float dist = length(vd);
	vec3 sdv = cross(tg, vd / max(dist, 0.01));
	float sl = length(sdv);
	sdv = sl > 0.001 ? sdv / sl : s1;
	float pxw = 2.0 * dist / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wd = p1.y * mix(1.0, mix(4.6, 1.7, COLOR.a), taut);
	float mn = pxw * min_px * mix(1.0, mix(4.6, 2.2, COLOR.a), taut) * 0.5;
	v_thin = clamp(wd / max(mn, 1e-4), 0.35, 1.0);
	wd = max(wd, mn);
	vec3 wp = q0 + sdv * (UV.x * 2.0 - 1.0) * wd * 2.4;
	v_c = COLOR;
	v_len = ln * p2.y;
	v_seed = sd;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0) * 2.4;      // 1 = 线自己的半宽
	float taut = v_c.r;
	float heat = v_c.g;
	float al = v_c.b;
	float y = UV.y * v_len;
	// 松线上慢慢爬的一点闪光；绷线上飞快跑的脉冲
	float crawl = pow(max(0.5 + 0.5 * sin(y * 0.23 - now * 2.6 + v_seed * 40.0), 0.0), 24.0);
	float pulse = pow(max(0.5 + 0.5 * sin(y * 0.35 - now * 34.0 + v_seed * 20.0), 0.0), 3.0);
	float body = 1.0 - smoothstep(0.70, 1.05, x);
	float a = body * mix(0.62, 1.0, max(crawl, heat)) * mix(v_thin, 1.0, 0.45);
	vec3 col = mix(mix(c_slack, c_red, v_c.a), c_core, max(crawl, heat * 0.5)) * a;
	if (taut > 0.01) {
		vec3 g = mix(c_gold, c_red, v_c.a);
		float core = 1.0 - smoothstep(0.34, 0.58, x);
		float sh = 1.0 - smoothstep(0.95, 1.10, x);
		float edge = 1.0 - smoothstep(1.28, 1.45, x);
		float halo = max(exp(-x * x * 0.62) - 0.03, 0.0);
		vec3 tc = mix(c_edge, g, sh);
		tc = mix(tc, c_core, max(core, sh * pulse * 0.8));
		vec3 tcol = tc * edge + g * halo * (0.55 + 0.45 * pulse) * (1.0 - edge);
		col = mix(col, tcol, taut);
		a = mix(a, edge, taut);
	}
	ALBEDO = col * al * gain;
	ALPHA = clamp(a * al, 0.0, 1.0);
}
