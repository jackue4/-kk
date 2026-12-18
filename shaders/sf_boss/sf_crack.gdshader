// SF-BOSS 要塌的那块桥面：裂纹从中间往边上爬、缝里透出蓝紫 → 品红的光，越快塌越亮、越密；边上一圈断口线。k：0 → 1 = 裂满，裂满就塌。
// 网格是这块桥面的多边形（UV = 相对块心的米数），UV2.x = 离边多远（0 边 → 1 中间）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform float k = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform vec3 c_vio : source_color = vec3(0.40, 0.42, 1.0);
uniform vec3 c_mag : source_color = vec3(1.0, 0.20, 0.72);

void fragment() {
	vec2 p = UV + vec2(seed * 3.1, seed * 1.7);
	float v = texture(nz_b, p * 0.11).b;
	float v2 = texture(nz_b, p * 0.27 + 0.4).b;
	float n = texture(nz_a, p * 0.05).r;
	float reach = smoothstep(1.0 - k * 1.25, 1.2 - k * 1.25, 1.0 - length(UV) / 7.5 + (n - 0.5) * 0.5);
	float crack = max(smoothstep(0.62, 0.82, v), smoothstep(0.7, 0.9, v2) * 0.7 * smoothstep(0.3, 0.8, k)) * reach;
	float edge = smoothstep(0.13, 0.02, UV2.x) * smoothstep(0.15, 0.7, k);
	float beat = 0.75 + 0.25 * sin(t * mix(7.0, 26.0, k));
	vec3 c = mix(c_vio, c_mag, smoothstep(0.4, 1.0, k + (n - 0.5) * 0.5));
	float g = clamp(crack + edge, 0.0, 1.0);
	vec3 col = c * g * (0.5 + 1.1 * k) * beat + vec3(1.0) * smoothstep(0.75, 1.0, g) * k * 0.8 * beat;
	col += c * 0.12 * k * beat * reach;
	ALBEDO = col;
	ALPHA = clamp(g * 0.6 + 0.16 * k * reach, 0.0, 1.0);
}
