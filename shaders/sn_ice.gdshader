shader_type spatial;
// 极寒吐息的冰棱（拳「日曜」，heroes/sn_fx.gd）：通透的淡蓝尖锥，一面亮一面暗，边上一线亮。
// 不受光、只有几步算 —— 原来用 StandardMaterial3D 的透明 + 边缘光，第一次放要现编两秒多。
render_mode unshaded, blend_mix, cull_back, depth_draw_opaque, shadows_disabled;

uniform vec4 c_low : source_color = vec4(0.16, 0.42, 0.86, 1.0);
uniform vec4 c_top : source_color = vec4(0.72, 0.92, 1.0, 1.0);
varying float v_h;
varying vec3 v_n;

void vertex() {
	v_h = VERTEX.y + 0.5;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(v_n);
	float lit = smoothstep(-0.1, 0.25, dot(n, normalize(vec3(0.5, 0.5, 0.35))));
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.5);
	vec3 col = mix(c_low.rgb, c_top.rgb, clamp(v_h * 0.75 + lit * 0.4, 0.0, 1.0));
	ALBEDO = mix(col, vec3(0.94, 0.99, 1.0), rim * 0.7);
	ALPHA = mix(0.78, 0.92, max(rim, v_h * 0.6));
}
