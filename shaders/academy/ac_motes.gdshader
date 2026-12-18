shader_type spatial;
// 门前的能量碎片：一颗颗小菱形绕着门盘旋着被吸进去（全在顶点里算，一次绘制）。实例 custom：x 相位、y 起始角、z 半径、w 大小
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float reach = 7.0;       // 从门前多远飞过来
uniform float speed = 0.22;

varying float fade;

vec3 C(vec3 s) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return s;
#else
	return pow(max(s, vec3(0.0)), vec3(2.2));
#endif
}

void vertex() {
	float t = fract(INSTANCE_CUSTOM.x + TIME * speed);
	float a = INSTANCE_CUSTOM.y + t * 5.0;
	float r = INSTANCE_CUSTOM.z * mix(1.0, 0.25, t * t);
	float s = INSTANCE_CUSTOM.w * sin(3.14159 * clamp(t, 0.0, 1.0));
	vec3 c = vec3(cos(a) * r, sin(a) * r, reach * (1.0 - t));
	float sp = TIME * 2.0 + INSTANCE_CUSTOM.x * 20.0;
	vec3 v = VERTEX * s;
	v.xz = vec2(v.x * cos(sp) - v.z * sin(sp), v.x * sin(sp) + v.z * cos(sp));
	VERTEX = v + c;
}

void fragment() {
	ALBEDO = C(COLOR.rgb) * 1.25;
}
