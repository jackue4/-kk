// 掀起来的石块（MultiMesh，显卡里自己飞）：实例变换 = 起飞点和大小；COLOR.rgb = 速度（(v / 40) * 0.5 + 0.5），COLOR.a 随机；INSTANCE_CUSTOM：x 第几秒起飞、y 活多久、z 地面多高（相对起点）、w 底色深浅
shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_back, shadows_disabled;
uniform float t = 0.0;
uniform float grav = 26.0;
uniform vec4 c_top : source_color = vec4(0.40, 0.42, 0.52, 1.0);
uniform vec4 c_low : source_color = vec4(0.13, 0.12, 0.23, 1.0);
uniform vec4 c_rim : source_color = vec4(0.72, 0.36, 1.0, 1.0);
varying vec3 wn;
varying float ag;
varying float sh;
void vertex() {
	vec3 v = (COLOR.rgb - 0.5) * 80.0;
	float s = t - INSTANCE_CUSTOM.x;
	float u = clamp(s / INSTANCE_CUSTOM.y, 0.0, 1.0);
	ag = u;
	sh = INSTANCE_CUSTOM.w;
	vec3 o = MODEL_MATRIX[3].xyz + v * max(s, 0.0) - vec3(0.0, 0.5 * grav * max(s, 0.0) * max(s, 0.0), 0.0);
	o.y = max(o.y, MODEL_MATRIX[3].y + INSTANCE_CUSTOM.z);
	float a = (COLOR.a * 2.0 - 1.0) * 9.0 * s + COLOR.a * 20.0;
	vec3 ax = normalize(vec3(sin(COLOR.a * 37.0), 0.4, cos(COLOR.a * 53.0)));
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz * step(0.0, s) * (1.0 - smoothstep(0.72, 1.0, u));
	p *= smoothstep(2.5, 9.0, distance(o, CAMERA_POSITION_WORLD));      // 飞到镜头跟前的缩没，不挡脸
	vec3 nn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float c = cos(a);
	float si = sin(a);
	p = p * c + cross(ax, p) * si + ax * dot(ax, p) * (1.0 - c);
	nn = nn * c + cross(ax, nn) * si + ax * dot(ax, nn) * (1.0 - c);
	wn = nn;
	VERTEX = (VIEW_MATRIX * vec4(o + p, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(nn, 0.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	vec3 n = normalize(wn);
	float l = smoothstep(-0.05, 0.12, dot(n, normalize(vec3(0.3, 0.8, -0.4))));
	vec3 c = mix(c_low.rgb, c_top.rgb, l) * (0.7 + 0.6 * sh);
	float under = smoothstep(0.1, -0.7, n.y);
	c += c_rim.rgb * under * (1.0 - smoothstep(0.02, 0.32, ag)) * 0.9;      // 底下被剑气映亮
	ALBEDO = c;
}
