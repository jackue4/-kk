// 半龙挂件的墨线（dragon_half.gdshader 的 next_pass）：只画背面、沿 TANGENT（搭网格时写的「从件中轴往外」方向）撑一圈，
// 线宽按米算、远了按距离放宽，亮地面上龙角 / 龙爪的轮廓读得出来。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform vec3 line_color : source_color = vec3(0.03, 0.06, 0.14);
uniform float width = 0.012;
uniform float fade = 1.0;

void vertex() {
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(vp.xyz);
	vec3 nv = (MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz;
	vp.xyz += normalize(nv) * width * clamp(dist / 4.0, 1.0, 5.0);
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	if (fade < 0.5) {
		discard;
	}
	ALBEDO = line_color;
}
