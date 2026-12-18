// SF-BOSS 天裂周围飘的小泡眼（「万目」的其余那些眼）：青蓝边的晶泡，里面一只粉白针芒的竖瞳，全都看着你。正对镜头，MultiMesh。
// INSTANCE_CUSTOM：r = 出来的先后、g = 种子、b = 眨眼相位、a = 有没有瞳（< 0.5 是空泡）
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
uniform float k = 1.0;
uniform float rage = 0.0;
uniform vec3 look_w = vec3(0.0);
uniform vec3 c_ink : source_color = vec3(0.045, 0.022, 0.14);
uniform vec3 c_vio : source_color = vec3(0.42, 0.22, 1.0);
uniform vec3 c_pink : source_color = vec3(1.0, 0.60, 0.88);
uniform vec3 c_cyan : source_color = vec3(0.36, 0.74, 1.0);
uniform vec3 c_red : source_color = vec3(1.0, 0.07, 0.16);

varying flat vec4 v_c;
varying flat vec2 v_look;

void vertex() {
	v_c = INSTANCE_CUSTOM;
	float sc = length(MODEL_MATRIX[0].xyz) * smoothstep(0.0, 0.4, k * 1.5 - v_c.r * 0.5);
	vec3 o = MODEL_MATRIX[3].xyz + vec3(0.0, sin(t * 0.5 + v_c.g * 40.0) * sc * 0.25, 0.0);
	vec4 c = VIEW_MATRIX * vec4(o, 1.0);
	vec3 lk = (VIEW_MATRIX * vec4(look_w, 1.0)).xyz - c.xyz;
	v_look = normalize(lk + vec3(0.0, 0.0, 1e-4)).xy;
	c.xy += VERTEX.xy * sc;
	POSITION = PROJECTION_MATRIX * c;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, -1.0) * 1.5;
	float r = length(p);
	if (r > 1.5) {
		discard;
	}
	float hz = sqrt(max(1.0 - r * r, 0.0));
	vec3 rimc = mix(c_cyan, c_red, rage * 0.7);
	vec3 col = vec3(0.0);
	float a = 0.0;
	float in_b = smoothstep(1.0, 0.95, r);
	float bl = fract(t * 0.09 + v_c.b);
	float op = bl > 0.95 ? abs(bl - 0.975) / 0.025 : 1.0;
	col += (c_ink * 0.9 + c_vio * 0.10 * texture(nz_a, p * 0.3 + v_c.g * 9.0).r) * in_b;
	col += rimc * pow(1.0 - hz, 3.0) * in_b * 1.4;
	a = in_b * 0.86;
	if (v_c.a > 0.5) {
		vec2 q = p - v_look * 0.34;
		q.y /= max(op, 0.05);
		float qr = length(q);
		float an = atan(q.y, q.x) / 6.2831853;
		float nd = texture(nz_a, vec2(an * 4.0 + v_c.g, 0.3)).r * texture(nz_b, vec2(an * 9.0, v_c.g)).r;
		vec3 fc = mix(mix(c_pink, vec3(1.0), 0.25), mix(c_red, vec3(1.0, 0.5, 0.2), 0.3), rage);
		float ray = smoothstep(0.12, 0.45, nd + 0.10) * exp(-qr * 2.9) * 2.0;
		col += fc * (ray + exp(-abs(q.y) * 22.0) * exp(-abs(q.x) * 2.6) * 0.8) * in_b * op;
		float pu = smoothstep(0.03, -0.01, abs(q.x) - 0.10 * (1.0 - pow(min(abs(q.y) / 0.5, 1.0), 1.6)));
		col = mix(col, vec3(0.01, 0.0, 0.03), pu * step(abs(q.y), 0.5) * in_b);
	}
	// 外面错开的一道弧、一圈淡光
	float ar = atan(p.y, p.x) / 6.2831853;
	col += rimc * smoothstep(0.035, 0.0, abs(r - 1.20)) * smoothstep(0.25, 0.5, abs(fract(ar + v_c.g * 7.0 + t * 0.02) - 0.5)) * 0.7;
	col += mix(c_vio, rimc, 0.3) * exp(-max(r - 1.0, 0.0) * 7.0) * (1.0 - in_b) * 0.35 * smoothstep(1.5, 1.2, r);
	ALBEDO = col;
	ALPHA = a;
}
