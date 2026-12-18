// 弹幕里的飞剑（MultiMesh，和 sg_comet 同一套弧线参数）：剑尖朝前的一柄晶剑（2026-12-17 照图一：刃口白亮、剑身半透的冰蓝，剑尖一点星芒）。模型总高 1、剑尖在 y = 0、剑柄在 y = 1
shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
uniform float now = 0.0;
uniform float size = 3.2;
varying vec3 tint;
varying float yy;
varying float hold;
varying float gold;
vec3 bez(vec3 a, vec3 b, vec3 c, float u) { return mix(mix(a, b, u), mix(b, c, u), u); }
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 p0 = o + MODEL_MATRIX[0].xyz;
	vec3 p1 = o + MODEL_MATRIX[1].xyz;
	vec3 p2 = o + MODEL_MATRIX[2].xyz;
	float s = (now - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	float app = clamp((now - INSTANCE_CUSTOM.x + 0.55) / 0.35, 0.0, 1.0);      // 起飞前先在原地凝出来
	float u = clamp(s, 0.0, 1.0);
	vec3 d = normalize(bez(p0, p1, p2, min(u + 0.02, 1.0)) - bez(p0, p1, p2, max(u - 0.02, 0.0)));
	vec3 c = bez(p0, p1, p2, u);
	c -= d * (1.0 - app) * 1.5 + d * smoothstep(-0.14, -0.02, s) * step(s, 0.0) * 0.8;
	vec3 x = normalize(cross(d, abs(d.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 z = cross(x, d);
	float ro = now * 9.0 * step(0.0, s) + COLOR.a * 6.28;
	vec3 x2 = x * cos(ro) + z * sin(ro);
	vec3 z2 = cross(x2, d);
	gold = step(1.0, INSTANCE_CUSTOM.w);
	float L = size * (0.55 + INSTANCE_CUSTOM.z * 1.1) * app * (1.0 - 0.45 * gold);      // 弹回去的那柄从主角身前起飞、离镜头近：做小，靠金色和尾迹显眼
	vec3 w = c - d * (VERTEX.y - 0.15) * L + (x2 * VERTEX.x + z2 * VERTEX.z) * L * 1.5;
	if (s > 1.0 || app <= 0.0) { w = vec3(0.0, -9999.0, 0.0); }
	tint = COLOR.rgb;
	yy = VERTEX.y;
	hold = 1.0 - step(0.0, s);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(normalize(x2 * NORMAL.x + z2 * NORMAL.z - d * NORMAL.y), 0.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	float fr = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.3);
	vec3 body = mix(tint, mix(vec3(0.86, 0.95, 1.0), vec3(1.0, 0.92, 0.6), gold), 0.45);
	// 刃口一圈白、剑身里一道道往后流的冷光、剑尖亮
	float flow = 0.5 + 0.5 * sin(yy * 26.0 - now * 30.0);
	vec3 c = body * (0.55 + 0.35 * flow * (1.0 - yy)) * (1.0 + 0.5 * gold) + vec3(1.0) * (pow(fr, 2.0) * 1.3 + exp(-yy * 9.0) * 1.1);
	c *= 1.0 - smoothstep(0.75, 1.0, yy) * 0.6;                  // 剑柄那头暗下去，前面的剑尖最亮
	float a = clamp(0.78 + 0.22 * fr, 0.0, 1.0);
	ALBEDO = c * a;
	ALPHA = a;
}
