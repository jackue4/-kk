// 墨线描边（背面外扩，挂在材质的 next_pass 上）：只画背面、沿法线撑出一圈，线宽按米算、远了按距离放宽，
// 白地 / 沙地 / 亮天空上靠它读出轮廓。
// 注意：硬边低模（方块、棱柱）的面法线在棱上是断开的，撑出去会裂缝 —— 给这类网格另写一份「从中轴往外」的平滑方向
// （存在 TANGENT 里，把 use_tangent 设 1），或者把法线磨平。团块类（烟 / 云）别用它，用 toon_puff 的本通道墨线。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform vec3 line_color : source_color = vec3(0.03, 0.05, 0.12);
uniform float width = 0.015;       // 米（近处）
uniform float use_tangent = 0.0;   // 1 = 沿 TANGENT 撑
uniform float fade = 1.0;

void vertex() {
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(vp.xyz);
	vec3 dir = use_tangent > 0.5 ? TANGENT : NORMAL;
	vec3 nv = (MODELVIEW_MATRIX * vec4(dir, 0.0)).xyz;
	vp.xyz += normalize(nv) * width * clamp(dist / 4.0, 1.0, 5.0);
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	if (fade < 0.5) {
		discard;
	}
	ALBEDO = line_color;
}
