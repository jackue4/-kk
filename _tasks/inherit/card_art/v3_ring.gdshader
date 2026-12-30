shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// 学院立体卡 · 光环：斜着套在立绘身上的一只环。转到卡面后头的那一半只能从窗口里看见（按视线和卡面的交点裁），前头那一半压在相框外面。
#include "res://shaders/card3d_inc.gdshaderinc"
uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D frame_tex : filter_linear, repeat_disable;
uniform mat4 to_card = mat4(1.0);
uniform vec3 cam_l = vec3(0.0, 3.2, 0.0);     // 镜头在卡的本地坐标里
uniform float k = 1.0;
varying vec3 v_p;
void vertex() { v_p = (to_card * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 c = texture(tex, UV);
	float vis = 1.0;
	if (v_p.y < 0.0) {
		vec3 x = mix(cam_l, v_p, cam_l.y / max(cam_l.y - v_p.y, 0.001));
		vis = 1.0 - texture(frame_tex, clamp(x.xz / vec2(1.0, 1.5) + 0.5, vec2(0.0), vec2(1.0))).a;
	}
	float front = smoothstep(-0.16, 0.2, v_p.y);
	ALBEDO = to_out(card_finish(c.rgb));
	ALPHA = c.a * k * vis * mix(0.5, 1.0, front) * alpha;
}
