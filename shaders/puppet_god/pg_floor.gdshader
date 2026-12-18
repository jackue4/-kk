// 台面：浅藕荷色石板 + 靛紫与金的嵌线（织机的经纬：同心环、十二支梭、外圈放射的丝）。受光、收真实投影；不反射。
shader_type spatial;
render_mode specular_disabled;
uniform vec3 c_a : source_color = vec3(0.93, 0.86, 0.95);
uniform vec3 c_b : source_color = vec3(0.86, 0.77, 0.91);
uniform vec3 c_in : source_color = vec3(0.40, 0.28, 0.62);
uniform vec3 c_gold : source_color = vec3(0.98, 0.74, 0.30);
uniform vec3 c_red : source_color = vec3(0.70, 0.12, 0.24);
uniform vec3 c_hot : source_color = vec3(1.0, 0.86, 0.45);
uniform float rad = 120.0;
uniform float weave = 0.0;      // 台面上的金线亮起来（缠丝 / 大招）
uniform float tm = 0.0;
uniform vec3 sun_fix = vec3(1.0);   // 兼容渲染的日光是另起一遍、在显示色里相加的，照搬会过曝：按这个系数压回和桌面档一样亮（pg_level.gd 算）
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float lnk(float d, float w, float aa) {
	return 1.0 - smoothstep(w, w + aa, abs(d));
}
void fragment() {
	float r = length(wp.xz);
	float an = atan(wp.z, wp.x);
	float aa = fwidth(r) * 1.3 + 0.01;
	float ra = max(r, 1.0);
	// 石板：一圈一圈错缝
	float ri = floor(r / 9.0);
	float cnt = ri * 6.0 + 6.0;
	float ap = an / TAU * cnt + fract(ri * 0.5) + cnt;
	float cellh = fract(sin(dot(vec2(ri, mod(floor(ap), cnt)), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 c = mix(c_a, c_b, step(0.5, cellh) * 0.8);
	float jr = min(fract(r / 9.0), 1.0 - fract(r / 9.0)) * 9.0;
	float ja = min(fract(ap), 1.0 - fract(ap)) / cnt * TAU * ra;
	float fade = 1.0 - smoothstep(0.25, 1.2, aa);
	c = mix(c, c_in, max(lnk(jr, 0.05, aa), lnk(ja, 0.05, aa)) * 0.35 * fade);
	// 中央：梭形十二芒
	float sg = TAU / 12.0;
	float a12 = abs(mod(an + sg * 0.5 + TAU, sg) - sg * 0.5) * ra;
	if (r > 13.0 && r < 37.0) {
		float u = (r - 13.0) / 24.0;
		float w = 2.1 * sin(pow(u, 0.6) * PI);
		float sp = 1.0 - smoothstep(w, w + aa, a12);
		c = mix(c, c_in, sp);
		c = mix(c, c_gold, lnk(a12 - w, 0.16, aa) * step(0.05, w));
		c = mix(c, c_gold, lnk(a12, 0.10, aa) * sp);
	}
	// 环
	float g = lnk(r - 12.0, 0.22, aa);
	g = max(g, lnk(r - 38.0, 0.22, aa));
	g = max(g, lnk(r - 40.2, 0.10, aa));
	g = max(g, lnk(r - 78.0, 0.18, aa));
	// 内圈的经线
	float n1 = 48.0;
	float w1 = abs(fract(an / TAU * n1 + 0.5) - 0.5) / n1 * TAU * ra;
	if (r > 40.2 && r < 78.0) {
		g = max(g, lnk(w1, 0.05, aa) * 0.75 * fade);
	}
	if (r < 12.0) {
		float w2 = abs(fract(an / TAU * 12.0 + 0.5) - 0.5) / 12.0 * TAU * ra;
		c = mix(c, c_red, 1.0 - smoothstep(10.2, 10.2 + aa, r));
		g = max(g, lnk(w2, 0.07, aa));
		g = max(g, lnk(r - 10.2, 0.14, aa));
		g = max(g, lnk(r - 5.0, 0.12, aa));
	}
	// 边：红毯一样的宽圈 + 金齿
	if (r > rad - 11.0) {
		c = mix(c, c_red, smoothstep(rad - 11.0, rad - 11.0 + aa, r));
		float tt = abs(fract(an / TAU * 180.0) - 0.5) * 2.0;
		g = max(g, 1.0 - smoothstep(tt * 2.2, tt * 2.2 + aa, r - (rad - 11.0)));
		g = max(g, lnk(r - (rad - 11.0), 0.3, aa));
		g = max(g, smoothstep(rad - 1.3, rad - 1.3 + aa, r));
	}
	c = mix(c, c_gold, g);
	if (weave > 0.001) {
		float fl = fract(r * 0.045 + tm * 0.8 + floor(an / TAU * n1) * 0.37);
		EMISSION = c_hot * (g * weave * (smoothstep(0.55, 1.0, fl) + 0.25));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
void light() {
	DIFFUSE_LIGHT += smoothstep(0.0, 0.02, dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR * sun_fix / PI;
}
