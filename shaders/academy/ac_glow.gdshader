shader_type spatial;
// 地上的光斑（路灯 / 传送门前）：三圈平涂的叠加圆，夜里才亮。COLOR = 光的颜色（实例色）。
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float k = 1.0;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float aa = fwidth(r);
	float v = 0.0;
	v += 0.40 * (1.0 - smoothstep(1.0 - aa * 2.0, 1.0, r));
	v += 0.30 * (1.0 - smoothstep(0.68 - aa, 0.68 + aa, r));
	v += 0.30 * (1.0 - smoothstep(0.36 - aa, 0.36 + aa, r));
	ALBEDO = COLOR.rgb * v * night * k;
}
