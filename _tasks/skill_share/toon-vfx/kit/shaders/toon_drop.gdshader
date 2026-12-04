// 赛璐璐水珠 / 碎点：硬边的歪圆点（白芯 + 一圈迎光色 + 一点本体色的边），不发光、不糊。
// 给 MultiMesh 用：每颗一张始终朝镜头的小方片（保留缩放 —— 竖着拉长 = 往上溅的水条）。
// INSTANCE_CUSTOM.x = 形状种子 0~1，.y = 剩余寿命 0~1（越少越小，0 = 收没）。MultiMesh 要开 use_custom_data。
// 换色就能当火星（白芯 + 黄 + 橙）、花瓣碎、灰烬、血点用。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_hi : source_color = vec3(0.97, 1.0, 1.0);
uniform vec3 col_light : source_color = vec3(0.55, 0.88, 1.0);
uniform vec3 col_mid : source_color = vec3(0.1, 0.5, 0.95);

varying vec2 cst;

void vertex() {
	// 公告板：只取位置和各轴缩放，朝向换成镜头的
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	cst = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float s = cst.x;
	float ang = atan(p.y, p.x);
	float r = length(p);
	float wob = 0.78 + 0.14 * sin(ang * 3.0 + s * 20.0) + 0.08 * sin(ang * 5.0 + s * 7.0);
	float life = clamp(cst.y, 0.0, 1.0);
	float edge = wob * (0.55 + 0.45 * life);
	vec3 col = r < edge * 0.55 ? col_hi : (r < edge * 0.85 ? col_light : col_mid);
	if (s > 0.6) {
		col = r < edge * 0.75 ? col_hi : col_light;      // 一部分是纯白的
	}
	ALBEDO = col;
	ALPHA = step(r, edge);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
