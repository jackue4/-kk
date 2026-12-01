// 空间跳跃（2026-11-26，scripts/space_jump.gd）：进洞 / 到达急停时荡开的空间波动。
// 始终朝向镜头的方面片（保留缩放），上面一道往外扩的光环：外沿细而亮，里面跟着一道淡的回波，环身随角度起伏、亮度有疏密。
// 加色、不读屏幕（手机便宜）；用面片而不用球壳：兼容渲染器里球壳从里外看法线不对，会糊成一个实心白盘。age 0 → 1 = 从生到灭。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float age = 0.0;
uniform vec4 tint : source_color = vec4(0.55, 0.9, 1.0, 1.0);

void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sc, INV_VIEW_MATRIX[1] * sc, INV_VIEW_MATRIX[2] * sc, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float d = r - 0.9 - sin(a * 6.0 + TIME * 5.0) * 0.015 - sin(a * 13.0 - TIME * 7.0) * 0.008;
	float band = exp(-d * d / 0.0012) + 0.45 * exp(-(d + 0.09) * (d + 0.09) / 0.004) + 0.2 * exp(-(d + 0.22) * (d + 0.22) / 0.012);
	float brk = 0.65 + 0.35 * sin(a * 9.0 + age * 12.0);
	float k = (1.0 - age) * (1.0 - age);
	vec3 col = mix(tint.rgb, vec3(1.0), exp(-d * d / 0.0004) * 0.7);
	ALBEDO = col * band * brk * k * 1.4;
}
