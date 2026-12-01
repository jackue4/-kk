shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// 启灵 · 星界里的粒子（2026-11-30，scripts/inherit/draw_stage.gd）：一个 MultiMesh，CPU 算位置，这里只管朝着镜头摆正。
// 每颗的自定义数据：x = 大小（米）、y = 转角、z = 样子（0 柔光点 / 1 四角星）、w = 沿自己的上方向拉长多少（流星火星）。
// 颜色 = 实例色（屏幕色，a = 浓淡），出口处桌面渲染器再转线性。

uniform sampler2D spark_tex : filter_linear_mipmap, repeat_disable;

varying float v_kind;

vec3 to_out(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

void vertex() {
	float sz = INSTANCE_CUSTOM.x;
	float rot = INSTANCE_CUSTOM.y;
	v_kind = INSTANCE_CUSTOM.z;
	vec2 q = VERTEX.xy;
	q.y *= 1.0 + INSTANCE_CUSTOM.w;
	float c = cos(rot);
	float s = sin(rot);
	q = vec2(q.x * c - q.y * s, q.x * s + q.y * c) * sz;
	vec4 vo = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vo.xy += q;
	POSITION = PROJECTION_MATRIX * vo;
}

void fragment() {
	float d = clamp(length(UV - 0.5) * 2.0, 0.0, 1.0);
	float a = pow(1.0 - d, 2.2);
	if (v_kind > 0.5) {
		a = texture(spark_tex, UV).a + pow(1.0 - d, 3.0) * 0.35;
	}
	ALBEDO = to_out(COLOR.rgb * a * COLOR.a);
}
