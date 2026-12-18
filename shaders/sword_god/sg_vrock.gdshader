// 虚空里的断柱、浮石、巨肋：两段式的黑曜石，朝着光环门的那一面描一道粉紫的亮边，裂缝里透光。漂着的会慢慢起伏。
// INSTANCE_CUSTOM：x 随机，y 漂多高（0 = 立在水里），z 从水里升上来的先后，w 裂光多少
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform vec3 gate = vec3(0.0, 0.2, 1.0);
uniform float rise = 1.0;
uniform float mood = 0.0;
uniform bool srgb_out = false;
uniform float vt = 0.0;
uniform float floor_y = 0.0;
varying vec3 wn;
varying vec3 wp;
varying vec4 cu;
void vertex() {
	cu = INSTANCE_CUSTOM;
	float r = clamp(rise * 1.6 - cu.z * 0.6, 0.0, 1.0);
	r = 1.0 - pow(1.0 - r, 3.0);
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = length(MODEL_MATRIX[1].xyz);
	p.y -= (1.0 - r) * (h * 1.15 + cu.y + 12.0);
	p.y += cu.y > 0.0 ? sin(vt * (0.25 + cu.x * 0.4) + cu.x * 40.0) * (1.0 + cu.x * 2.5) : 0.0;
	wp = p;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 g = normalize(gate);
	float l = dot(n, g);
	float tx = texture(nz_b, wp.xz * 0.05 + wp.y * vec2(0.031, 0.043)).r;
	float tx2 = texture(nz_b, vec2(wp.x + wp.z, wp.y) * 0.11).b;
	vec3 c = mix(vec3(0.060, 0.038, 0.135), vec3(0.23, 0.145, 0.42), smoothstep(0.0, 0.10, l + (tx - 0.5) * 0.3));
	c *= 0.75 + 0.5 * tx2;
	c = mix(c, vec3(0.80, 0.50, 1.0), smoothstep(0.62, 0.72, l + (tx - 0.5) * 0.25) * 0.35);
	float rim = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.5) * smoothstep(-0.35, 0.5, l + 0.3);
	c += vec3(1.0, 0.62, 1.0) * rim * 0.95;
	float ck = smoothstep(0.045, 0.0, abs(tx - 0.5)) * cu.w;
	c += vec3(0.95, 0.40, 1.0) * ck * (0.7 + 0.3 * sin(vt * 1.3 + cu.x * 30.0));
	float ds = length(CAMERA_POSITION_WORLD - wp);
	vec3 mist = vec3(0.26, 0.16, 0.50);      // 远处的塔压成深紫的剪影，不要发亮
	float low = exp(-max(wp.y - floor_y, 0.0) * 0.10) * 0.45;
	c = mix(c, mist, clamp(smoothstep(120.0, 1100.0, ds) * 0.62 + low, 0.0, 0.85));
	float lm = dot(max(c, vec3(0.0)), vec3(0.40, 0.36, 0.24));
	vec3 rd = mix(vec3(0.045, 0.004, 0.022), vec3(0.50, 0.030, 0.062), smoothstep(0.03, 0.44, lm));
	rd = mix(rd, vec3(0.98, 0.24, 0.12), smoothstep(0.40, 0.66, lm));
	rd = mix(rd, vec3(1.0, 0.86, 0.62), smoothstep(0.64, 1.0, lm));
	ALBEDO = pow(max(mix(c, rd, mood), vec3(0.0)), vec3(srgb_out ? 0.80 : 1.75));
}
