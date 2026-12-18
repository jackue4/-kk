// PH-01 车库地面：中间浅灰、往外渐黑（只靠这一张面就把展台托出来），淡淡的停车位标线；不要反射（负责人 2026-12-14：场景不加反射）
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec3 c_in = vec3(0.80, 0.81, 0.84);
uniform vec3 c_out = vec3(0.025, 0.026, 0.03);
uniform float pulse = 0.0;          // 换车时脚下扫过的一圈亮
varying vec3 wp;

vec3 enc(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

float box_line(vec2 p, vec2 h, float w) {
	vec2 d = abs(p) - h;
	float o = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + fwidth(o) * 1.5, abs(o));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wp.xz;
	float d = length((q - vec2(0.6, -1.2)) * vec2(0.62, 1.0));
	float k = smoothstep(1.5, 15.0, d);
	vec3 c = mix(c_in, c_out, k);
	// 停车位标线：展台一圈大框 + 左后方几道斜纹块（参考图地上那几块浅色标记）
	float ln = box_line(q - vec2(0.0, 0.0), vec2(2.9, 3.9), 0.08) * 0.5;
	ln = max(ln, box_line(q - vec2(-7.2, -2.0), vec2(2.4, 3.6), 0.06) * 0.35);
	vec2 hq = q - vec2(4.6, 4.2);
	float hatch = step(abs(hq.x), 1.6) * step(abs(hq.y), 0.9) * step(0.55, fract((hq.x + hq.y) * 1.4));
	ln = max(ln, hatch * 0.18);
	c = mix(c, vec3(1.0), ln * (1.0 - k) * 0.55);
	// 换车：脚下一圈亮往外扫
	if (pulse > 0.0) {
		float r = length(q);
		float rr = mix(1.2, 7.0, 1.0 - pulse);
		c += vec3(0.55, 0.75, 1.0) * (1.0 - smoothstep(0.0, 0.35, abs(r - rr))) * pulse * 0.5;
	}
	ALBEDO = enc(c);
	ROUGHNESS = 1.0;
}
