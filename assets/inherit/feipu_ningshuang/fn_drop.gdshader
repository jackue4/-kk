// 飞瀑凝霜的水珠（2026-12-02 动漫版）：参考图里漫天的白色小水珠 / 水花碎片 —— 硬边的白点（白芯 + 一圈浅青 + 一点正蓝的边），不发光、不糊。
// 用在 fn_spray.gd 的 MultiMesh 上：每颗一个朝镜头的小方片（保留缩放：竖着拉长 = 往上溅的水条），INSTANCE_CUSTOM.x = 形状种子、.y = 剩下的寿命（0 → 收没）。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_hi : source_color = vec3(0.97, 1.0, 1.0);
uniform vec3 col_light : source_color = vec3(0.55, 0.88, 1.0);
uniform vec3 col_mid : source_color = vec3(0.1, 0.5, 0.95);

varying vec2 cst;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	cst = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float s = cst.x;
	// 形状：不是正圆 —— 歪一点的水滴 / 碎块（按种子挑）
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
