// 熔岩虚影（rb_ghost）前面那一遍：透明队列里只写深度、不出颜色，让后面半透明那遍只留最靠前的一层面（同 fozhang_faxiang_depth 的做法：
// 深度往后推 3 厘米，最靠前的一层稳稳通过）。淡到看不见 / 贴着镜头的部分不写深度。
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_always, shadows_disabled;

uniform vec2 near_fade = vec2(2.0, 5.0);
uniform float alpha = 1.0;

void vertex() {
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz += normalize(vp.xyz) * 0.03;
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	if (alpha < 0.3 || length(VERTEX) < mix(near_fade.x, near_fade.y, 0.5)) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
