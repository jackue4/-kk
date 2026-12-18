// 斩点：绷线上告诉你「就砍这儿、还剩多久」的记号 —— 一枚横着的梭形刃光 + 一圈随时间收拢的细环。朝镜头、大小按屏幕保底（手机小屏也看得见）
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform vec3 c_core : source_color = vec3(1.0, 1.0, 0.94);
uniform vec3 c_hot : source_color = vec3(1.0, 0.85, 0.30);
uniform vec3 c_warn : source_color = vec3(1.0, 0.25, 0.30);
uniform vec3 c_ink : source_color = vec3(0.22, 0.05, 0.20);
uniform float left = 1.0;       // 还剩多少时间 1 → 0
uniform float k = 1.0;
uniform float t = 0.0;
uniform float rot = 0.0;        // 刃光斜着：垂直于线
uniform float size = 2.6;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float d = length(INV_VIEW_MATRIX[3].xyz - c);
	float mn = 2.0 * d / PROJECTION_MATRIX[1][1] * 0.085;
	float s = max(size, mn);
	VERTEX = (VIEW_MATRIX * vec4(c, 1.0)).xyz + vec3(VERTEX.xy * s, 0.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float cs = cos(rot);
	float sn = sin(rot);
	vec2 q = vec2(p.x * cs + p.y * sn, -p.x * sn + p.y * cs);
	float r = length(p);
	float bl = abs(q.y) * 13.0 / max(1.0 - abs(q.x) / 0.98, 0.001);
	float blade = 1.0 - smoothstep(0.75, 1.0, bl);
	float bink = 1.0 - smoothstep(1.35, 1.7, bl);
	float rr = mix(0.26, 0.88, left);
	float rw = 0.052;
	float ring = 1.0 - smoothstep(rw * 0.6, rw, abs(r - rr));
	float rink = 1.0 - smoothstep(rw * 1.4, rw * 1.8, abs(r - rr));
	float tgt = 1.0 - smoothstep(0.014, 0.026, abs(r - 0.26));
	vec3 rc = mix(c_warn, c_hot, smoothstep(0.15, 0.5, left));
	float a = max(max(bink, rink * 0.85), tgt);
	vec3 c = c_ink * a;
	c = mix(c, rc, max(ring, tgt));
	c = mix(c, c_core, blade);
	float fl = 0.5 + 0.5 * sin(t * 16.0);
	c += c_hot * max(exp(-r * r * 7.0) - 0.02, 0.0) * (0.75 + 0.45 * fl) * (1.0 - a * 0.7);
	ALBEDO = c * k;
	ALPHA = a * k;
}
