// 单柄巨剑虚影：从裂缝里伸出来的、大招里拿在手上的。模型总高 1、剑尖 y = 0。clip_n 不为零时，裂缝那一面后头的部分不画（= 真的从里面伸出来）
shader_type spatial;
render_mode unshaded, cull_back, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 col = vec3(0.6, 0.3, 1.0);
uniform vec3 hot = vec3(1.0, 0.92, 1.0);
uniform vec3 clip_p = vec3(0.0);
uniform vec3 clip_n = vec3(0.0);
uniform float form = 1.0;       // 从柄往尖长出来
uniform float k = 0.0;          // 散掉 0 → 1
uniform float heat = 0.0;
uniform float len = 20.0;
varying vec3 wp;
varying vec3 wn;
varying float yy;
varying vec3 lp;
float h1(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	yy = VERTEX.y;
	lp = VERTEX;
}
void fragment() {
	float cd = dot(wp - clip_p, clip_n);
	bool cl = dot(clip_n, clip_n) > 0.1;
	if (cl && cd < 0.0) { discard; }
	if (1.0 - yy > form) { discard; }
	vec3 n = wn / max(length(wn), 1e-4);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float fr = pow(1.0 - clamp(abs(dot(n, v)), 0.0, 1.0), 1.4);
	float nz = texture(nz_b, vec2(wp.x + wp.z, wp.y * 0.6) * 1.8 / len + vec2(0.0, TIME * 0.35)).r;
	float fl = texture(nz_b, vec2(yy * 0.7 + TIME * 0.9, (wp.x + wp.z) * 0.02)).b;
	vec4 tx = texture(tex, UV);
	float lum = dot(tx.rgb, vec3(0.35, 0.5, 0.15));
	float a = 0.93;
	a *= mix(1.0, smoothstep(0.28, 0.62, nz), smoothstep(0.62, 1.0, yy) * 0.8);
	a *= smoothstep(k * 1.25 - 0.22, k * 1.25, nz * 0.8 + 0.12);
	// 剑身：墨紫底 + 流动的暗纹；中间一道发光的剑脊，脊两边刻着一格格往剑尖流的符文
	float ax = abs(lp.x);
	vec3 deepc = col * col * 0.10 + vec3(0.010, 0.004, 0.030);
	vec3 c = mix(deepc, col * col * 0.55, smoothstep(0.42, 0.75, nz) * 0.55 + clamp(lum * 0.8 - 0.1, 0.0, 0.45));
	float blade = 1.0 - smoothstep(0.60, 0.66, yy);
	float spine = exp(-ax * 420.0) + 0.35 * exp(-ax * 90.0);
	vec2 cell = vec2(floor(yy * 46.0 + TIME * 1.6), floor(ax * 130.0));
	vec2 cf = abs(fract(vec2(yy * 46.0 + TIME * 1.6, ax * 130.0)) - 0.5);
	float rune = step(0.55, h1(cell)) * smoothstep(0.42, 0.34, max(cf.x, cf.y)) * step(0.012, ax) * step(ax, 0.034);
	c += (col * col * 1.6 + hot * 0.35) * (spine * 1.2 + rune * 0.85) * blade * (0.75 + heat * 0.25);
	c += col * col * fr * 0.16 + hot * pow(fr, 6.0) * 0.35;
	c += hot * (smoothstep(0.66, 0.86, fl) * 0.22 * heat + exp(-yy * 30.0) * (0.25 + heat * 0.25));
	c += hot * smoothstep(form - 0.04, form, 1.0 - yy) * 1.2 * (1.0 - step(0.995, form));
	if (cl) {
		float e = exp(-cd * 30.0 / len);
		c += hot * e * 1.1;
		a = max(a, e * 0.9);
	}
	a = clamp(a, 0.0, 1.0) * 0.94;
	a *= smoothstep(2.5, 9.0, length(CAMERA_POSITION_WORLD - wp));      // 扫过镜头跟前不糊脸
	ALBEDO = c * a;
	ALPHA = a;
}
