shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// 图鉴古卷 · 灯光里的浮尘（2026-11-30，scripts/inherit/codex_book.gd）：一批小面片（MultiMesh），位置全在顶点里按时间飘（不占脚本），
// 永远朝着镜头；离灯近的亮、远的看不见；每粒有自己的明灭。INSTANCE_CUSTOM = (相位, 快慢, 大小, 亮度)。

#include "res://shaders/codex_bend.gdshaderinc"

varying float v_a;

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = cu.x * 6.2831853;
	float tm = TIME * (0.25 + cu.y * 0.4);
	base += vec3(sin(tm * 0.7 + ph) * 0.45 + sin(tm * 0.23 + ph * 2.0) * 0.3, sin(tm * 0.31 + ph * 1.7) * 0.4 + fract(tm * 0.05 + cu.x) * 0.9 - 0.45, cos(tm * 0.5 + ph * 1.3) * 0.4);
	float sz = 0.016 + cu.z * 0.03;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 wp = base + (right * VERTEX.x + up * VERTEX.y) * sz;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	vec3 l = LAMP - base;
	float att = 1.0 / (1.0 + dot(l, l) / 26.0);
	float tw = (0.55 + 0.45 * sin(TIME * (0.8 + cu.y * 1.7) + ph * 3.0)) * sin(fract(tm * 0.05 + cu.x) * 3.14159265);
	v_a = att * tw * (0.35 + cu.w * 0.65) * 2.2;
}

void fragment() {
	vec2 d = UV - 0.5;
	float r = dot(d, d) * 4.0;
	float a = exp(-r * 5.0) * (1.0 - smoothstep(0.7, 1.0, r));
	ALBEDO = to_out(vec3(1.0, 0.84, 0.6) * a * v_a);
}
