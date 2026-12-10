// boss_kit：晶体的墨色描边（倒壳法，挂在 bk_crystal 的 next_pass）。晶体网格是平面法线，沿法线外推会在棱上裂开，
// 所以改成从轴心往外推：方向按节点的非等比缩放换算到世界里、推 w 米（不管晶体被拉得多细长，描边一样粗）。cut 要和本体同步设。
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec4 ink : source_color = vec4(0.14, 0.03, 0.2, 1.0);
uniform float w = 0.14;
uniform vec3 pivot = vec3(0.0, 0.45, 0.0);
uniform float cut = 0.0;

varying vec3 wpos;

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	sc = max(sc, vec3(0.0001));
	vec3 d = (VERTEX - pivot) * sc;
	VERTEX += normalize(d + vec3(0.0, 0.0001, 0.0)) * w / sc;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float h3(vec3 p) {
	vec3 q = floor(p * 2.5);
	return fract(sin(dot(q, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void fragment() {
	if (cut > 0.0 && h3(wpos) < cut) {
		discard;
	}
	ALBEDO = ink.rgb;
}
