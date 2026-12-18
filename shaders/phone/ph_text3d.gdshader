// PH-01 车库后面那排滚动的 3D 大字：正面白、侧面蓝到紫（参考视频里 AUTO MODDING 那排字），两头渐隐进黑里。不吃光，自己定色
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 bg = vec3(0.02, 0.021, 0.026);
uniform float fade_x = 7.0;          // 离中心这么远开始暗
uniform float fade_w = 9.0;
varying vec3 n_obj;
varying vec3 wp;

vec3 enc(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

void vertex() {
	n_obj = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float front = smoothstep(0.6, 0.9, n_obj.z);
	float up = n_obj.y * 0.5 + 0.5;
	vec3 side = mix(vec3(0.2, 0.22, 0.62), vec3(0.46, 0.24, 0.74), clamp(up + n_obj.x * 0.3, 0.0, 1.0));
	vec3 face = mix(vec3(0.97, 0.97, 1.0), vec3(0.78, 0.8, 0.88), clamp(1.0 - wp.y / 3.2, 0.0, 1.0) * 0.6);
	vec3 c = mix(side, face, front);
	float f = smoothstep(fade_x, fade_x + fade_w, abs(wp.x));
	c = mix(c, bg, f);
	ALBEDO = enc(c);
}
