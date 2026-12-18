// SF-BOSS 登场：被黑洞卷走的东西（se_gate.gd，MultiMesh）。一块块从桥面、海面拔起来，绕着黑洞越转越近、越拉越长，到边上就没了，一轮接一轮。
// 实例原点 = 出发点（世界）；INSTANCE_CUSTOM：r = 种子、g = 先后、b = 多快、a = 0 黑石 / 1 亮晶
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 hub = vec3(0.0);
uniform vec3 nrm = vec3(0.0, 0.0, 1.0);       // 绕着转的轴
uniform float t = 0.0;
uniform float eat = 0.0;
uniform float gone = 0.0;                     // 塌的那一下：全都一口吸进去
uniform vec3 sun_d = vec3(0.35, 0.8, 0.45);

varying flat vec4 v_c;
varying vec3 v_w;
varying float v_u;

vec3 rot(vec3 v, vec3 a, float w) {
	return v * cos(w) + cross(a, v) * sin(w) + a * dot(a, v) * (1.0 - cos(w));
}

vec3 path(vec3 o, float u) {
	vec3 d = o - hub;
	float k = pow(1.0 - u, 1.6);
	vec3 p = rot(d * k, nrm, (2.6 + 2.0 * fract(v_c.r * 7.0)) * u * u);
	return hub + mix(p, p - nrm * dot(p, nrm), u);          // 越近越贴到吸积盘那个平面上
}

void vertex() {
	v_c = INSTANCE_CUSTOM;
	vec3 o = MODEL_MATRIX[3].xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	float cyc = t * (0.22 + 0.20 * v_c.b) + v_c.g;
	float u = clamp(fract(cyc), 0.0, 1.0);
	u = max(u, gone);
	v_u = u;
	vec3 c = path(o, u);
	vec3 dir = normalize(path(o, min(u + 0.02, 1.0)) - c + vec3(1e-4));
	float on_near;
	vec3 ax = normalize(vec3(sin(v_c.r * 61.0), cos(v_c.r * 97.0), 0.3));
	vec3 lv = (VERTEX - vec3(0.0, 0.5, 0.0)) * vec3(0.62 + 0.5 * v_c.g, 1.1 + 1.3 * v_c.b, 0.5);       // 长短厚薄不一的碎块
	on_near = smoothstep(14.0, 34.0, distance(c, CAMERA_POSITION_WORLD));                   // 别糊在镜头上
	vec3 v = rot(lv, ax, v_c.r * 20.0 + t * (1.0 + 3.0 * v_c.b) * (1.0 - u)) * sc;
	float on = smoothstep(0.0, 0.10, u) * smoothstep(1.0, 0.90, u) * smoothstep(v_c.g * 0.7, v_c.g * 0.7 + 0.25, eat);
	// 拉成面条
	float st = smoothstep(0.45, 0.95, u);
	float al = dot(v, dir);
	v = mix(v, (v - dir * al) * 0.35, st) + dir * al * st * 7.0;
	v_w = c + v * on * on_near;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(v_w, 1.0));
}

void fragment() {
	vec3 n = normalize(cross(dFdx(v_w), dFdy(v_w)));
	vec3 vw = normalize(CAMERA_POSITION_WORLD - v_w);
	n *= sign(dot(n, vw) + 1e-5);
	float nl = dot(n, normalize(sun_d));
	vec3 rock = nl > 0.2 ? vec3(0.36, 0.33, 0.50) : (nl > -0.2 ? vec3(0.17, 0.14, 0.30) : vec3(0.06, 0.04, 0.14));
	vec3 ice = nl > 0.2 ? vec3(0.78, 0.74, 1.0) : (nl > -0.2 ? vec3(0.42, 0.26, 0.86) : vec3(0.18, 0.08, 0.44));
	vec3 col = mix(rock, ice, v_c.a);
	col = mix(col, vec3(1.0, 0.62, 1.0), smoothstep(0.55, 0.98, v_u) * 0.9);
	ALBEDO = col;
}
