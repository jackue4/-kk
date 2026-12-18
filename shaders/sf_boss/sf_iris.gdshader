// SF-BOSS 一只画出来的眼睛：万目（满天的眼）/ 海面巨眼 / 雾中三目 / 地上的瞳印，都是这一份。
// 形：上下眼睑两道弧（open 0 闭 → 1 睁）、虹膜的放射丝、竖瞳、睫毛一样往外甩的尖刺；眼白是墨紫的虚空，不是白的。
// bill = 1：正对镜头（MultiMesh 或单片都行）；INSTANCE_CUSTOM：r = 睁开的先后、g = 种子、b = 眨眼相位、a = 大小抖动（单片时用 uniform）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform bool bill = false;
uniform bool multi = false;
uniform float open = 1.0;
uniform float rage = 0.0;          // 0 金 → 1 红
uniform float power = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform vec3 look_w = vec3(0.0);   // 它在看的世界坐标
uniform vec2 look = vec2(0.0);     // 不正对镜头时：瞳孔偏移（−1~1）
uniform float slit = 0.16;         // 竖瞳多窄
uniform bool socket = false;       // Boss 晶框里的眼窝：一整片虚空 + 两道眼睑，不画虹膜（眼珠是模型自己的）
uniform vec3 c_gold : source_color = vec3(1.0, 0.76, 0.22);
uniform vec3 c_red : source_color = vec3(1.0, 0.10, 0.16);
uniform vec3 c_vio : source_color = vec3(0.40, 0.26, 1.0);
uniform vec3 c_mag : source_color = vec3(1.0, 0.20, 0.78);

varying flat vec4 v_c;
varying flat vec2 v_look;

void vertex() {
	v_c = multi ? INSTANCE_CUSTOM : vec4(0.0, seed, 0.0, 0.0);
	v_look = look;
	if (bill) {
		vec3 o = MODEL_MATRIX[3].xyz;
		float sc = length(MODEL_MATRIX[0].xyz);
		vec4 c = VIEW_MATRIX * vec4(o, 1.0);
		vec3 lk = (VIEW_MATRIX * vec4(look_w, 1.0)).xyz - c.xyz;
		v_look = normalize(lk + vec3(0.0, 0.0, 1e-4)).xy;
		c.xy += VERTEX.xy * sc;
		POSITION = PROJECTION_MATRIX * c;
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);      // 写过 POSITION 的着色器每条分支都得写
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = bill ? -p.y : p.y;
	float sd = v_c.g * 17.0 + seed;
	float op = multi ? clamp(open * 1.6 - v_c.r * 0.6, 0.0, 1.0) : open;
	// 眨一下
	float bl = fract(t * 0.13 + v_c.b);
	if (multi && bl > 0.965) {
		op *= abs(bl - 0.9825) / 0.0175;
	}
	float ax = abs(p.x);
	// 眼睑：两道弧，中间最高；闭着时是一条线
	float lidh = (1.0 - pow(ax / 0.86, 1.7)) * 0.46;
	float e = lidh * op - abs(p.y);              // > 0 = 眼里
	float n = texture(nz_a, vec2(p.x * 0.7 + sd, p.y * 0.5 + t * 0.05)).r;
	float ink = step(ax, 0.86) * smoothstep(0.0, 0.03, e);
	vec3 iris_c = mix(c_gold, c_red, rage);
	vec3 col = vec3(0.0);
	float a = 0.0;
	// 眼里：虚空底 + 虹膜 + 竖瞳
	vec2 q = p - v_look * vec2(0.16, 0.10);
	float r = length(q * vec2(1.0, 0.96));
	float an = atan(q.y, q.x) / 6.2831853;
	float fib = texture(nz_b, vec2(r * 0.22 - t * 0.03 + sd, an * 7.0)).r;
	float ir = smoothstep(0.40, 0.36, r);
	vec3 ic = mix(iris_c * iris_c * 0.28 + c_mag * 0.05, iris_c, smoothstep(0.42, 0.72, fib + (0.22 - r) * 0.9));
	ic = mix(ic, vec3(1.0, 0.97, 0.86), smoothstep(0.86, 1.05, fib + (0.14 - r) * 1.9));
	// 两圈放射丝（疏密、长短都不齐）+ 外缘一圈暗环 + 瞳孔边上的亮晕：不加这几样，大尺寸看着像一片橙子
	float f2 = texture(nz_a, vec2(an * 11.0, r * 0.35 + sd)).r;
	float crp = texture(nz_b, vec2(an * 3.0 + 0.37, r * 0.9 + sd)).g;
	ic *= mix(0.45, 1.25, smoothstep(0.30, 0.70, f2));
	ic = mix(ic, iris_c * iris_c * vec3(0.30, 0.16, 0.34), smoothstep(0.20, 0.31, r + (crp - 0.5) * 0.14) * 0.8);
	ic += mix(iris_c, vec3(1.0, 0.93, 0.74), 0.55) * exp(-max(r - 0.07, 0.0) * 13.0) * smoothstep(0.25, 0.65, fib + f2 * 0.3) * 0.75;
	ic += iris_c * smoothstep(0.028, 0.0, abs(r - 0.372 + (crp - 0.5) * 0.02)) * 0.8;
	float pw = slit * (0.75 + 0.25 * sin(t * 1.7 + sd));
	float pu = smoothstep(0.03, -0.01, abs(q.x) - pw * 0.5 * sqrt(max(1.0 - pow(q.y / 0.31, 2.0), 0.0)) ) * step(abs(q.y), 0.31);
	ic = mix(ic, vec3(0.015, 0.0, 0.04), pu);
	vec3 base = vec3(0.05, 0.02, 0.12) + c_vio * 0.16 * smoothstep(0.35, 0.8, n);
	vec3 inside = mix(base, ic, ir);
	inside *= 0.55 + 0.45 * smoothstep(0.0, 0.16, e);
	col += inside * ink;
	a = ink * 0.94;
	// 眼睑的亮边 + 外面的睫刺
	float lash = texture(nz_b, vec2(p.x * 1.9 + sd, 0.2 + t * 0.06)).g;
	float out_d = -e;
	float edge = exp(-abs(e) * 60.0) * smoothstep(0.92, 0.8, ax);
	col += mix(c_vio, vec3(0.9, 0.95, 1.0), 0.55) * edge * 1.1;
	float sp = step(0.0, out_d) * smoothstep(lash * lash * 0.55 * (0.3 + 0.7 * op), 0.0, out_d) * smoothstep(1.0, 0.7, ax) * smoothstep(1.0, 0.8, abs(p.y));
	col += mix(c_vio, c_mag, smoothstep(0.1, 0.8, ax + n * 0.3 - 0.1)) * sp * (0.65 + 0.4 * rage);
	// 一圈很淡的光
	col += iris_c * exp(-length(p * vec2(0.8, 1.5)) * 4.0) * 0.22 * op * (1.0 - ink);
	if (socket) {
		float sr = length(p);
		float sw = texture(nz_a, vec2(an * 2.0 + sr * 0.9 - t * 0.05, sr * 0.8 - t * 0.12)).r;
		vec3 vo = vec3(0.022, 0.008, 0.06) + mix(c_vio, c_mag, rage) * smoothstep(0.52, 0.86, sw) * 0.42 * smoothstep(0.1, 0.8, sr);
		col = mix(vo * 0.45, vo, ink);                                        // 睑外更黑
		col += mix(mix(c_vio, vec3(0.92, 0.95, 1.0), 0.6), iris_c, rage * 0.6) * exp(-abs(e) * 34.0) * smoothstep(0.92, 0.7, ax) * 1.5;
		col += mix(c_vio, c_mag, sw) * sp * 0.5;
		a = 0.97 * smoothstep(1.0, 0.94, sr);
		ALBEDO = col * power * a;
		ALPHA = a;
	} else {
	float show = smoothstep(0.0, 0.08, op + 0.02);
	ALBEDO = col * power * show;
	ALPHA = clamp(a * power * show, 0.0, 1.0);
	}
}
