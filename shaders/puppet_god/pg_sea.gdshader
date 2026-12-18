// 戏台底下的云海：噪声硬切三档，慢慢淌；远处融进地平线的颜色
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform sampler2D nz : filter_linear_mipmap, repeat_enable;
uniform vec3 a1 : source_color = vec3(1.0, 0.90, 0.80);
uniform vec3 a2 : source_color = vec3(0.96, 0.68, 0.72);
uniform vec3 a3 : source_color = vec3(0.62, 0.46, 0.82);
uniform vec3 hz : source_color = vec3(1.0, 0.86, 0.62);
uniform vec3 b1 : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 b2 : source_color = vec3(0.84, 0.93, 1.0);
uniform vec3 b3 : source_color = vec3(0.60, 0.78, 0.98);
uniform vec3 hz2 : source_color = vec3(1.0, 0.97, 0.88);
uniform float dawn = 0.0;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wp.xz * 0.0021;
	float n = texture(nz, p + vec2(TIME * 0.0016, TIME * 0.0007)).r * 0.6 + texture(nz, p * 2.7 - vec2(TIME * 0.0024, 0.0)).r * 0.3 + texture(nz, p * 7.3).r * 0.1;
	float aa = fwidth(n) + 0.004;
	float k1 = smoothstep(0.46 - aa, 0.46 + aa, n);
	float k2 = smoothstep(0.55 - aa, 0.55 + aa, n);
	vec3 c = mix(mix(a3, b3, dawn), mix(a2, b2, dawn), k1);
	c = mix(c, mix(a1, b1, dawn), k2);
	float d = length(wp.xz);
	ALBEDO = mix(c, mix(hz, hz2, dawn), smoothstep(500.0, 2600.0, d));
}
