// VH-01 载具：刹车灯 / 大灯的光点（四张朝前朝后的小片一个网格；COLOR.r = 1 大灯、0 尾灯）。顺着视线往镜头挪一点，不被车壳挡住
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_back, fog_disabled;
uniform float brake = 0.0;
uniform float head = 0.0;
varying float v_h;
void vertex() {
	v_h = COLOR.r;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - min(0.12 / max(length(v.xyz), 0.2), 0.1);
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float halo = max(exp(-r * r * 5.0) - 0.01, 0.0) * smoothstep(1.0, 0.7, r);
	float core = smoothstep(0.34, 0.20, r);
	vec3 c = v_h > 0.5 ? (vec3(1.0, 0.93, 0.75) * (halo * 0.7 + core) * head) : (vec3(1.0, 0.07, 0.09) * halo * 1.1 + vec3(1.0, 0.45, 0.40) * core * 0.9) * (0.12 + 0.88 * brake);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	c = pow(max(c, vec3(0.0)), vec3(2.2)) * 1.4;
#endif
	ALBEDO = c;
}
