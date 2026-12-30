shader_type spatial;
// TT-01 东京湾的水（远景）：深靛水面 + 斜看时反出地平线的粉 + 一条条硬边的碎光（城市灯火的倒影）。不吃光照。
render_mode unshaded, cull_back;

uniform bool srgb_in = true;
uniform vec3 deep = vec3(0.09, 0.12, 0.36);
uniform vec3 sky_c = vec3(0.78, 0.36, 0.64);
uniform sampler2D wave_noise : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 vd = normalize(v_wp - CAMERA_POSITION_WORLD);
	float graze = 1.0 - clamp(-vd.y * 3.0, 0.0, 1.0);
	vec2 p = v_wp.xz;
	float n = texture(wave_noise, p * vec2(0.004, 0.012) + TIME * vec2(0.0, 0.002)).r;
	float n2 = texture(wave_noise, p * vec2(0.011, 0.03) + 0.37).r;
	vec3 col = mix(deep, sky_c, graze * graze * 0.65);
	float glint = step(0.62, n * 0.6 + n2 * 0.4);
	col += mix(vec3(1.0, 0.70, 0.45), vec3(1.0, 0.45, 0.75), step(0.5, n2)) * glint * 0.18 * graze;
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
}
