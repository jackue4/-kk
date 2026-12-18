// VH-01 载具：别人车上的氮气火焰（vh_flame 的省事版，网格是一截圆筒，轴 +y 指向车尾）
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D nz : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
uniform float power = 0.0;
varying float v_z;
void vertex() {
	v_z = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	float n = textureLod(nz, vec2(UV.x, v_z * 0.45 - t * 2.6), 0.0).r - 0.5;
	VERTEX.xz *= mix(0.95, 1.3, smoothstep(0.0, 0.18, v_z)) * (1.0 - v_z * sqrt(v_z)) * (1.0 + n * 0.7 * v_z);
}
void fragment() {
	float z = clamp(v_z, 0.0, 1.0);
	float f = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.001, 1.0);
	float n = texture(nz, vec2(UV.x * 2.0, z * 0.8 - t * 3.6)).b;
	float b = smoothstep(0.05, 0.75, f) * (1.0 - smoothstep(0.35, 1.0, z)) * smoothstep(0.28, 0.62, n + (1.0 - z) * 0.55);
	vec3 c = mix(vec3(0.16, 0.80, 1.0), vec3(0.45, 0.25, 1.0), z) * b * 1.2 + vec3(0.8, 0.95, 1.0) * f * f * f * (1.0 - smoothstep(0.1, 0.6, z));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	c = pow(max(c, vec3(0.0)), vec3(2.2)) * 1.3;
#endif
	ALBEDO = c * power;
}
