// 神龙灵体的深度底（dragon_bend_ghost 前面那一遍）：透明队列里只写深度、不出颜色（ALPHA = 0），
// 让后面的半透明那遍只留下最靠前的一层面。
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_always, shadows_disabled;

#include "res://shaders/dragon_bend.gdshaderinc"

void vertex() {
	vec3 sm = TANGENT;
	vec3 n = NORMAL;
	vec3 v = bend_vertex(VERTEX, UV2, TIME, n, sm);
	VERTEX = v;      // 片元里按离镜头的距离丢像素要用弯过的位置（POSITION 照旧自己算）
	// 深度往后推 3 厘米：两个着色器各算一遍顶点，深度不会逐位相等；推一点后，半透明那遍最靠前的一层稳稳通过，后面的层被挡
	vec4 vp = MODELVIEW_MATRIX * vec4(v, 1.0);
	vp.xyz += normalize(vp.xyz) * 0.03;
	POSITION = PROJECTION_MATRIX * vp;
}

uniform vec2 near_fade = vec2(3.0, 6.0);   // 同 dragon_bend_ghost：淡掉的那段不写深度（不然看不见的龙身还挡着后面的东西）

void fragment() {
	if (length(VERTEX) < mix(near_fade.x, near_fade.y, 0.5)) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
