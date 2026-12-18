// SF-BOSS 登场：天上的黑洞（正对镜头的面片，se_gate.gd）。纯黑的视界 + 一圈光子环 + 斜着的吸积盘（盘的背面被引力弯到上下两边，绕成一圈），
// 外面大片的丝按对数螺线往里卷。k = 多大；eat = 吸得多狠；crush = 塌成一个点；burst = 塌完那一下的光。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform bool lite = false;
uniform float k = 0.0;
uniform float eat = 0.0;
uniform float crush = 0.0;
uniform float spin = 0.0;
uniform float t = 0.0;
uniform float tilt = -0.32;
uniform vec3 c_vio : source_color = vec3(0.36, 0.20, 1.0);
uniform vec3 c_mag : source_color = vec3(0.95, 0.26, 0.95);
uniform vec3 c_ice : source_color = vec3(0.70, 0.88, 1.0);
uniform vec3 c_hot : source_color = vec3(1.0, 0.92, 0.98);

void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz);
	vec4 c = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	c.xy += VERTEX.xy * sc;
	POSITION = PROJECTION_MATRIX * c;
}

// 盘：r 用视界半径做单位，an 圈；越靠里越白
vec4 disk(float r, float an, float dop) {
	float on = smoothstep(1.55, 1.9, r) * smoothstep(5.2, 2.6, r);
	float s1 = texture(nz_b, vec2(an * 2.0 + spin * 0.55 / sqrt(r), r * 0.34)).r;
	float s2 = texture(nz_a, vec2(an * 5.0 + spin * 0.9 / sqrt(r), r * 0.9)).r;
	float f = smoothstep(0.25, 0.85, s1 * 0.6 + s2 * 0.55);
	vec3 c = mix(c_vio, c_mag, smoothstep(4.6, 2.9, r));
	c = mix(c, mix(c_ice, c_hot, 0.6), smoothstep(2.9, 1.8, r));
	return vec4(c * (0.25 + 1.6 * f) * dop, (0.35 + 0.65 * f)) * on;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r0 = length(p);
	if (r0 > 1.0 || k <= 0.001) {
		discard;
	}
	float fade = smoothstep(1.0, 0.55, r0);
	float c = cos(tilt);
	float s = sin(tilt);
	p = mat2(vec2(c, s), vec2(-s, c)) * p;
	float rh = 0.085 * k * (1.0 - crush) + 0.0005;                  // 视界半径
	vec2 q = p / rh;
	float r = length(q);
	float an = atan(q.y, q.x) / 6.2831853;
	vec3 col = vec3(0.0);
	float a = 0.0;
	// 往里卷的丝：对数螺线，越靠里越密越亮
	float lg = log(r0 + 0.02);
	float n1 = texture(nz_b, vec2(an * 2.0 + lg * 0.55 + spin * 0.06, lg * 0.50 + t * (0.25 + 0.5 * eat))).r;
	float n2 = texture(nz_a, vec2(an * 6.0 + lg * 1.50 + spin * 0.10, lg * 0.35 + t * (0.35 + 0.7 * eat))).r;
	float n3 = lite ? 0.5 : texture(nz_b, vec2(an * 13.0 + lg * 3.0 + spin * 0.16, lg * 0.6 + t * 0.9)).r;
	float fil = pow(smoothstep(0.42, 0.88, n1 * 0.45 + n2 * 0.45 + n3 * 0.22), 1.6);
	float near = exp(-max(r0 - rh, 0.0) * 4.2);
	col += mix(c_vio, mix(c_mag, c_ice, n2), near) * fil * (0.30 + 1.5 * near) * eat * fade;
	col += c_vio * near * 0.30 * k * fade;
	a = max(a, (near * 0.55 + fil * 0.25 * near) * eat * fade);
	// 背面的盘被弯上来：绕着视界的一圈，上面厚下面薄
	float arc = smoothstep(1.0, 1.18, r) * exp(-max(r - 1.25, 0.0) * mix(3.4, 1.7, step(0.0, q.y)));
	float af = texture(nz_b, vec2(an * 4.0 + spin * 0.5, r * 0.5)).r;
	float dop = 1.0 + 0.65 * q.x / max(r, 0.01);                    // 转过来的那半边更亮
	col += mix(c_mag, c_hot, exp(-abs(r - 1.2) * 4.0)) * arc * (0.35 + 1.1 * af) * dop * min(k * 1.5, 1.0);
	a = max(a, arc * 0.85);
	// 视界
	float hole = smoothstep(1.04, 0.98, r);
	col *= 1.0 - hole;
	a = max(a, hole);
	// 光子环：极细、极亮
	col += c_hot * exp(-pow((r - 1.07) / 0.045, 2.0)) * 1.7 * min(k * 2.0, 1.0);
	// 正面的盘：从前面横着扫过去
	vec2 dq = vec2(q.x, q.y / 0.20);
	float dr = length(dq);
	vec4 fr = disk(dr, atan(dq.y, dq.x) / 6.2831853, dop);
	float front = smoothstep(0.10, -0.10, q.y) + (1.0 - smoothstep(0.10, -0.10, q.y)) * step(1.04, r);
	fr *= front * min(k * 1.6, 1.0);
	col = col * (1.0 - fr.a * 0.8) + fr.rgb;
	a = max(a, fr.a * 0.9);
	// 横着的一线光
	col += mix(c_mag, c_ice, 0.5) * exp(-abs(p.y) / (rh * 0.10)) * exp(-abs(p.x) * 3.4) * (0.35 + 0.65 * eat) * fade * k;
	// 塌下去：一个白点 + 十字
	float cr = smoothstep(0.35, 1.0, crush);
	col += c_hot * cr * (exp(-r0 * 60.0) * 2.0 + exp(-abs(p.x) * 170.0) * exp(-abs(p.y) * 4.0) + exp(-abs(p.y) * 220.0) * exp(-abs(p.x) * 7.0) * 0.7);
	a = clamp(a, 0.0, 1.0) * mix(1.0, 0.3, cr);
	ALBEDO = col * fade;
	ALPHA = a * fade;
}
