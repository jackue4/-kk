// SF-BOSS 蓄力的黑球（参考图一左边那颗）：正对镜头的面片。中间一颗纯黑的球，边上一圈很亮的细边、红 / 黄 / 青错开的色差，
// 外面绕着细电弧和被吸进去的丝；k = 蓄了多少（0~1）；burst 0→1 = 放出来那一下：黑球翻成爆亮的蓝白团。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform float k = 0.0;
uniform float burst = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform vec3 c_ice : source_color = vec3(0.72, 0.90, 1.0);
uniform vec3 c_vio : source_color = vec3(0.36, 0.30, 1.0);
uniform vec3 c_mag : source_color = vec3(1.0, 0.20, 0.78);

void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz);
	vec4 c = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	c.xy += VERTEX.xy * sc;
	c.z += sc * 0.2;
	POSITION = PROJECTION_MATRIX * c;
}

float ring(float r, float r0, float w) {
	return exp(-pow((r - r0) / w, 2.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float an = atan(p.y, p.x) / 6.2831853;
	float fade = smoothstep(1.0, 0.7, r);
	float rb = mix(0.05, 0.24, k);                 // 黑球半径
	float wob = (texture(nz_a, vec2(an * 2.0 + seed, t * 0.7)).r - 0.5) * 0.025;
	// 亮边：三色各错开
	float w = 0.012 + 0.012 * k;
	vec3 rim = vec3(ring(length(p + vec2(0.016, 0.004)), rb + wob, w), ring(r, rb + wob, w), ring(length(p - vec2(0.016, 0.004)), rb + wob, w));
	vec3 col = rim * vec3(0.75, 0.6, 0.95);
	// 左边一弯红、再外一弯黄（镜片色差），右边一线冰蓝
	float ls = smoothstep(0.1, -0.9, p.x / max(r, 0.01) + 0.15 * p.y / max(r, 0.01));
	col += vec3(1.5, 0.08, 0.12) * ring(length(p + vec2(0.035 * k, 0.0)), rb, 0.022) * ls * 1.3;
	col += vec3(1.3, 0.75, 0.05) * ring(length(p + vec2(0.062 * k, 0.0)), rb, 0.011) * ls;
	// 光晕
	col += c_vio * exp(-max(r - rb, 0.0) * 7.0) * 0.55 * k;
	// 被吸进去的丝：往里流
	float sw = an + (r - rb) * 0.55 - t * 0.12;
	float n = texture(nz_b, vec2(sw * 3.0 + seed, r * 0.8 + t * 0.9)).r * 0.7 + texture(nz_a, vec2(sw * 5.0, r * 1.4 + t * 1.4)).b * 0.6;
	float fil = smoothstep(0.78, 0.95, n) * smoothstep(rb, rb + 0.06, r) * fade * k;
	col += mix(c_mag, c_ice, smoothstep(0.2, 0.7, r)) * fil * 1.1;
	// 电弧：绕着球跳
	float arcn = texture(nz_a, vec2(an * 3.0 + floor(t * 17.0) * 0.31, seed)).r;
	float arc = exp(-abs(r - rb - 0.05 - arcn * 0.2) * 95.0) * step(0.5, fract(an * 2.0 + floor(t * 11.0) * 0.23));
	col += c_ice * arc * k * 1.3;
	float a = smoothstep(rb + 0.006, rb - 0.012, r) * step(0.001, k);
	col *= 1.0 - a * 0.96;
	// 爆开：蓝白的一大团，带往四周刺的尖
	if (burst > 0.0) {
		float b = burst * (2.0 - burst);
		float sp = pow(texture(nz_b, vec2(an * 4.0 + seed, 0.3 + t * 0.15)).r, 3.0);
		float br = mix(0.12, 0.46, b) * (1.0 + sp * 1.3);
		float core = smoothstep(br, br * 0.35, r);
		float life = 1.0 - smoothstep(0.55, 1.0, burst);
		vec3 bc = mix(c_vio * 1.1, mix(c_ice, vec3(1.0), smoothstep(0.35, 0.8, core)), smoothstep(0.05, 0.45, core)) * (0.5 + core);
		col = mix(col, bc * core, life * smoothstep(0.0, 0.1, burst));
		a = mix(a, core * 0.95, smoothstep(0.0, 0.1, burst)) * life;
		col += (c_ice * 0.6 + c_mag * 0.3) * exp(-r * 4.5) * life * fade;
	}
	ALBEDO = col * fade;
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
