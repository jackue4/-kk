// 涩谷海岸（CO-01）的海：一张跟着镜头走的网格（近密远疏）。青绿 → 湛蓝按离岸距离过渡，水面花纹是手绘式的亮线网 + 风带，
// 岸边三道往里推的白浪 + 贴岸的泡沫。不反射天空、不透明、没有全屏效果。形状的起伏只在近处，高度不参与碰撞。
shader_type spatial;
render_mode cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D shore : filter_linear, repeat_disable;       // 0.5 = 水线，±200 米，带符号平方根
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform bool srgb_in = true;
uniform float sea = 2.0;
uniform float far_z = 2500.0;
uniform vec3 c_shal = vec3(0.60, 0.93, 0.88);
uniform vec3 c_mid = vec3(0.20, 0.74, 0.82);
uniform vec3 c_deep = vec3(0.10, 0.48, 0.78);
uniform vec3 c_far = vec3(0.30, 0.62, 0.90);
uniform vec3 c_foam = vec3(0.98, 1.0, 1.0);
uniform vec3 haze = vec3(0.74, 0.88, 0.99);
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.3);
uniform vec3 sun_col = vec3(1.0, 0.97, 0.86);
uniform float rough_sea = 1.0;
varying vec3 w;
varying float v_d;
float shore_d(vec2 p) {
	float q = (textureLod(shore, (p + 2048.0) / 4096.0, 0.0).r - 0.5) * 2.0;
	return sign(q) * q * q * 200.0;
}
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(p.xz, CAMERA_POSITION_WORLD.xz);
	float near = 1.0 - smoothstep(90.0, 420.0, d);
	if (near > 0.0) {
		float sd = shore_d(p.xz);
		float k = near * smoothstep(0.0, 60.0, sd) * rough_sea;
		p.y += k * (sin(p.x * 0.11 + TIME * 0.9) * 0.16 + sin(p.z * 0.13 - TIME * 1.1 + p.x * 0.05) * 0.16 + sin((p.x - p.z) * 0.31 + TIME * 1.7) * 0.05);
		p.y += near * 0.10 * sin(TIME * 0.55) * (1.0 - smoothstep(0.0, 30.0, sd));        // 岸边轻轻涨退
	}
	w = p;
	v_d = d;
	// 远的顶点沿视线拉回视距以内：屏幕上的位置不变，海平线不会被裁掉
	vec3 v = p - CAMERA_POSITION_WORLD;
	float l = length(v);
	if (l > far_z) { p = CAMERA_POSITION_WORLD + v * (far_z / l); }
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	if (abs(w.x) < 958.0 && abs(w.z) < 958.0) { discard; }
	float sd = shore_d(w.xz);
	float t = TIME;
	float dist = length(w.xz - CAMERA_POSITION_WORLD.xz);
	vec2 p = w.xz;
	float n0 = texture(noise, p * 0.0021 + vec2(t * 0.0016, 0.0)).r;
	float n1 = texture(noise, p * 0.013 + vec2(t * 0.006, t * 0.004)).r;
	float n2 = texture(noise, p * 0.021 - vec2(t * 0.005, t * 0.007) + 0.37).r;
	// 底色：岸边浅 → 中 → 深，分界随噪声摆动，边上硬一点
	float dd = sd + (n0 - 0.5) * 60.0 + (n1 - 0.5) * 14.0;
	vec3 c = mix(c_shal, c_mid, smoothstep(4.0, 34.0, dd));
	c = mix(c, c_deep, smoothstep(70.0, 190.0, dd));
	float patch_ = smoothstep(0.48, 0.53, n0 * 0.7 + n1 * 0.3);
	c = mix(c, mix(c_mid, c_deep, 0.55), patch_ * 0.35 * smoothstep(90.0, 190.0, dd));
	// 亮线网（水波的网眼）：两层噪声等值线
	float ridge = abs(n1 - n2);
	float aw = fwidth(ridge) * 1.2;
	float net = (1.0 - smoothstep(0.020, 0.032 + aw, ridge)) * (1.0 - smoothstep(0.02, 0.10, aw));
	// 脚边：大网眼换成更细更密的一层，再撒点碎光
	float nk = 1.0 - smoothstep(35.0, 110.0, dist);
	float f1 = texture(noise, p * 0.052 + vec2(t * 0.013, t * 0.009)).r;
	float f2 = texture(noise, p * 0.071 - vec2(t * 0.011, t * 0.015) + 0.21).r;
	float fr = abs(f1 - f2);
	float fa = fwidth(fr);
	float fnet = (1.0 - smoothstep(0.018, 0.030 + fa, fr)) * (1.0 - smoothstep(0.04, 0.16, fa));
	c = mix(c, c * 0.93, nk * smoothstep(0.50, 0.53, f1 * 0.5 + f2 * 0.5));
	c += vec3(0.20, 0.24, 0.20) * c_foam * fnet * nk;      // 亮线跟着浪沫的颜色暗，夜里不发白
	c = mix(c, c_foam, nk * 0.8 * smoothstep(0.715, 0.735, f1 * 0.6 + texture(noise, p * 0.19 - t * 0.02).r * 0.4));
	net *= mix(1.0, 0.25, nk);
	c += vec3(0.16, 0.20, 0.17) * c_foam * net * (1.0 - smoothstep(60.0, 420.0, dist)) * mix(1.0, 0.55, smoothstep(20.0, 120.0, sd));
	// 风带：细长的白线，远海一道道
	float sn = texture(noise, vec2(p.x * 0.0045 + p.y * 0.0009, p.y * 0.030 - p.x * 0.004) + vec2(t * 0.003, t * 0.005)).r;
	float sm = texture(noise, p * 0.0031 + 0.6).r;
	float as = fwidth(sn);
	float streak = smoothstep(0.685 - sm * 0.05, 0.70 - sm * 0.05 + as, sn) * smoothstep(40.0, 110.0, sd);
	c = mix(c, c_foam, streak * 0.55 * (1.0 - smoothstep(700.0, 2200.0, dist)));
	// 太阳一侧的碎光
	vec3 vd = normalize(CAMERA_POSITION_WORLD - w);
	float az = max(dot(normalize(vd.xz + 1e-4), -normalize(sun_dir.xz + 1e-4)), 0.0);
	float sp = texture(noise, vec2(p.x * 0.09, p.y * 0.09) + vec2(t * 0.021, -t * 0.017)).r * texture(noise, p.yx * 0.07 - t * 0.013).r;
	c += sun_col * smoothstep(0.43, 0.47, sp) * pow(az, 6.0) * 0.45 * smoothstep(30.0, 120.0, dist) * (1.0 - smoothstep(900.0, 2400.0, dist));
	// 岸边：三道往里推的浪 + 贴岸泡沫
	if (sd < 60.0) {
		float wob = (n1 - 0.5) * 12.0 + (texture(noise, p * 0.006 + 0.2).r - 0.5) * 16.0;
		float ph = (sd + wob) / 15.0 + t * 0.085;
		float k = fract(ph);
		float id = floor(ph);
		float br = texture(noise, p * 0.05 + id * 0.31).r;
		float line = smoothstep(0.0, 0.03, k) * (1.0 - smoothstep(0.05 + br * 0.14, 0.10 + br * 0.30, k));
		float holes = smoothstep(0.40, 0.46, texture(noise, p * 0.17 + vec2(t * 0.02, 0.0)).r + (1.0 - smoothstep(0.02, 0.12, k)) * 0.3);
		float env = smoothstep(58.0, 26.0, sd) * smoothstep(0.28, 0.40, texture(noise, p * 0.009 + id * 0.17).r);
		c = mix(c, c_foam, line * holes * env * 0.92);
		float lace = smoothstep(0.47, 0.50, texture(noise, p * 0.12 + vec2(t * 0.012, -t * 0.01)).r * 0.65 + n2 * 0.35 + 0.10 * (1.0 - smoothstep(0.0, 9.0, sd)));
		float run = 2.6 + 2.2 * sin(t * 0.55 + (n0 - 0.5) * 9.0);
		c = mix(c, c_foam, max((1.0 - smoothstep(run - 0.7, run, sd)) * 0.95, lace * (1.0 - smoothstep(5.0, 13.0, sd)) * 0.8));
	}
	// 远处往天际收
	c = mix(c, c_far, smoothstep(500.0, 2600.0, dist) * 0.75);
	c = mix(c, haze, smoothstep(1600.0, 8200.0, dist));
	ALBEDO = vec3(0.0);
	EMISSION = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
