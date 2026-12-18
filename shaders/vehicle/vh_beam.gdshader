// VH-01 载具：夜里车头前面路上的两道光（贴地的加色片）。顺着视线往镜头挪一点，路面有点起伏也不会被埋掉
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
uniform float lum = 0.0;
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - min(0.45 / max(length(v.xyz), 1.0), 0.06);
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float z = clamp(UV.y, 0.0, 1.0);   // 0 车头 → 1 最远（插值会冒出极小的负数，pow 一下就是 NaN、被泛光糊成一团白）
	float x = UV.x * 2.0 - 1.0;
	float w = mix(0.05, 0.40, z);
	float a1 = (x - mix(0.06, 0.40, z)) / w;
	float a2 = (x + mix(0.06, 0.40, z)) / w;
	float g = exp(-a1 * a1) + exp(-a2 * a2);
	float f = smoothstep(0.0, 0.05, z) * (1.0 - z) * (1.0 - z) * 1.5;
	f *= 1.0 - smoothstep(0.75, 1.0, abs(x));
	vec3 c = vec3(1.0, 0.93, 0.76) * g * f * lum;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = c * 0.42;
#else
	ALBEDO = c * 0.30;
#endif
}
