// 星球外的一圈大气辉光（2026-11-26 星球飞行）：始终朝向镜头的方形面片，放在星球中心——星球本体不透明、写深度，
// 面片落在球心那一层，所以剪影以内的部分被球挡住，只露出外面一圈。叠加混合。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 col_atm : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform float inner = 0.74;        // 星球半径 / 面片半边长
uniform float strength = 0.9;

void vertex() {
	// 绕着球心转向镜头（面片尺寸由网格本身定，所以不带物体缩放）
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float r = d / inner;
	float g = (1.0 - smoothstep(1.0, 1.0 / inner, r)) * smoothstep(0.9, 1.0, r);
	g = g * g;
	ALBEDO = col_atm.rgb * strength;
	ALPHA = g;
}
