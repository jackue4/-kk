// 神龙实体的描边（dragon_bend.gdshader 的 next_pass）：只画背面、沿磨平的法线在视空间里往外撑一圈墨线，
// 亮地面（试剑台白地）上也读得出轮廓。线宽按米算、远了按距离放宽（同 hero_skin_outline）。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

#include "res://shaders/dragon_bend.gdshaderinc"

uniform vec3 line_color : source_color = vec3(0.04, 0.07, 0.16);
uniform float width = 0.04;
uniform float alpha = 1.0;
uniform vec2 near_fade = vec2(1.5, 3.5);

void vertex() {
	vec3 sm = TANGENT;
	vec3 n = NORMAL;
	vec3 v = bend_vertex(VERTEX, UV2, TIME, n, sm);
	VERTEX = v;      // 片元里按离镜头的距离丢像素要用弯过的位置（POSITION 照旧自己算）
	vec4 vp = MODELVIEW_MATRIX * vec4(v, 1.0);
	float dist = length(vp.xyz);
	// 头尾细、身子粗一点
	float w = width * clamp(dist / 9.0, 1.0, 4.0) * (body_len / 10.0 * 0.4 + 0.6);
	vec3 nv = (MODELVIEW_MATRIX * vec4(sm, 0.0)).xyz;
	vp.xyz += normalize(nv) * w;
	POSITION = PROJECTION_MATRIX * vp;
	if (UV2.x > 0.5) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);    // 飘带是单片，不描（整片丢到视锥外）
	}
}

void fragment() {
	float al = alpha * smoothstep(near_fade.x, near_fade.y, length(VERTEX));
	if (al < 0.999 && al < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = line_color;
}
