// VH-01 载具：黄氮点火那一下往后荡开的一圈气浪（正对车尾的方片）；u 0 → 1 = 荡开。圈是噪声撕碎的细环，不是实心圆盘
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D nz : filter_linear_mipmap, repeat_enable;
uniform float u = 1.0;
uniform vec3 col = vec3(1.0, 0.75, 0.2);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) / 6.2831853;
	float n = texture(nz, vec2(a * 3.0, u * 0.6 + r * 0.3)).b;
	float R = mix(0.22, 0.90, 1.0 - (1.0 - u) * (1.0 - u));
	float w = mix(0.10, 0.025, u);
	float d = (r - R + (n - 0.5) * 0.10) / w;
	float ring = exp(-d * d);
	float d2 = (r - R * 0.72 + (n - 0.5) * 0.14) / (w * 0.6);
	ring += 0.5 * exp(-d2 * d2);
	float g = ring * smoothstep(0.25, 0.65, n + (1.0 - u) * 0.4) * (1.0 - u) * smoothstep(1.0, 0.9, r);
	vec3 c = mix(col, vec3(1.0), clamp(g - 0.5, 0.0, 1.0));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	c = pow(max(c, vec3(0.0)), vec3(2.2));
#endif
	ALBEDO = c * g * 1.3;
}
