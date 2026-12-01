// 金刚佛掌法相的深度底（fozhang_faxiang 前面那一遍，2026-11-30）：透明队列里只写深度、不出颜色（ALPHA = 0），
// 让后面的半透明那遍只留下最靠前的一层面。同 dragon_bend_depth 的做法：深度往后推 3 厘米，半透明那遍最靠前的一层稳稳通过。
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_always, shadows_disabled;

uniform vec2 near_fade = vec2(2.5, 6.5);   // 同 fozhang_faxiang：淡掉的那段不写深度（看不见的腿别挡着后面的东西）
uniform float alpha = 1.0;                 // 散去到很淡时也不写深度
uniform vec2 low_fade = vec2(-100.0, -99.0);   // 同 fozhang_faxiang：淡掉的下半身不写深度
uniform float unit = 1.0;
varying float ly;

void vertex() {
	ly = VERTEX.y * unit;
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz += normalize(vp.xyz) * 0.03;
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	if (alpha < 0.3 || length(VERTEX) < mix(near_fade.x, near_fade.y, 0.5) || ly < mix(low_fade.x, low_fade.y, 0.5)) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
