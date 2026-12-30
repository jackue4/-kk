// 近密远疏、跟随视点的海。水线由原有海岸距离场决定，浪峰只影响渲染。
// 两个不同方向的涌浪、天际反照与时段颜色合成在同一次绘制，不读屏幕。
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
varying vec4 sea_world;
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
	// 远的顶点沿视线拉回视距以内：屏幕上的位置不变，海平线不会被裁掉
	vec3 v = p - CAMERA_POSITION_WORLD;
	float l = length(v);
	// 压缩前的齐次坐标。远处低密度网格仍准确沿着共用距离场的水线。
	float s = min(1., far_z / max(.001, l));
	sea_world = vec4(p, 1.) * s;
	if (l > far_z) { p = CAMERA_POSITION_WORLD + v * s; }
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec3 w = sea_world.xyz / max(.0001, sea_world.w);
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
	c += vec3(0.16, 0.20, 0.17) * c_foam * net * (1.0 - smoothstep(60.0, 420.0, dist)) * mix(1.0, 0.30, smoothstep(20.0, 120.0, sd));
	// 不同尺度的斜向波列。以粗纹理扭转波峰，贴着表面看时出现一层天光。
	vec3 vd = normalize(CAMERA_POSITION_WORLD - w);
	float grazing = 1. - clamp(abs(vd.y),0.,1.);
	float view_k = grazing*grazing*grazing;
	vec2 wind = vec2(.816*p.x+.578*p.y, .816*p.y-.578*p.x);
	vec2 swell = vec2(.598*p.x-.801*p.y, .801*p.x+.598*p.y);
	float long_crest = texture(noise,wind*vec2(.0058,.0167)+vec2(.0017,-.0072)*t + .116*n0).r;
	float chop = texture(noise,swell*vec2(.0117,.0237)+vec2(-.006,.012)*t + .035*n2).r;
	float chop_k = .574*long_crest+.426*chop;
	float slope = (chop_k-.49)*rough_sea;
	float offshore = smoothstep(12.,115.,sd);
	float horizon = smoothstep(800.,2120.,dist);
	float glancing = clamp(view_k+.42*slope,0.,1.);
	c = mix(c,mix(c_far,haze,.259),glancing*mix(.145,.474,offshore));
	float face = smoothstep(.477,.519,chop_k);
	c *= mix(.973,1.025,face);
	c += c_far*slope*.135*offshore;
	// 远海只保留小片白沫，像素足迹大的时候收掉亮点，避免掠海时跳闪。
	float width = .009 + min(.086, fwidth(chop_k)*.83);
	float whitecap = smoothstep(.668-width*.22,.679+width,chop_k);
	float breakup = smoothstep(.363,.62,n1*.57+n2*.43);
	c = mix(c, c_foam, whitecap*breakup*.22*offshore*(1.-horizon));
	vec2 to_light = normalize(sun_dir.xz+vec2(1e-4));
	float az = max(dot(normalize(vd.xz+vec2(1e-4)),-to_light),0.);
	float spec_lobe = pow(az,18.) * (1.-horizon);
	float glint = smoothstep(.606,.635+width,f1*.46+f2*.28+chop_k*.26);
	float sparkle = glint*.35+whitecap*.25+.069*view_k;
	c += sun_col*spec_lobe*sparkle*smoothstep(.061,.212,sun_dir.y)*smoothstep(2.,60.,sd);
	// 岸边：三道往里推的浪 + 贴岸泡沫
	if (sd < 60.0) {
		float wob = (n1 - 0.5) * 12.0 + (texture(noise, p * 0.006 + 0.2).r - 0.5) * 16.0;
		float ph = (sd + wob) / 15.0 + t * 0.085;
		float k = fract(ph);
		float id = floor(ph);
		float br = texture(noise, p * 0.05 + id * 0.31).r;
		float line = smoothstep(0.0, 0.03, k) * (1.0 - smoothstep(0.05 + br * 0.14, 0.10 + br * 0.30, k));
		float holes = smoothstep(0.40, 0.46, texture(noise, p * 0.17 + vec2(t * 0.02, 0.0)).r + (1.0 - smoothstep(0.02, 0.12, k)) * 0.3);
		float env = (1.0 - smoothstep(26.0, 58.0, sd)) * smoothstep(0.28, 0.40, texture(noise, p * 0.009 + id * 0.17).r);
		c = mix(c, c_foam, line * holes * env * 0.92);
		float lace = smoothstep(0.47, 0.50, texture(noise, p * 0.12 + vec2(t * 0.012, -t * 0.01)).r * 0.65 + n2 * 0.35 + 0.10 * (1.0 - smoothstep(0.0, 9.0, sd)));
		float run = 2.6 + 2.2 * sin(t * 0.55 + (n0 - 0.5) * 9.0);
		c = mix(c, c_foam, max((1.0 - smoothstep(run - 0.7, run, sd)) * 0.95, lace * (1.0 - smoothstep(5.0, 13.0, sd)) * 0.8));
	}
	// 远处往天际收
	c = mix(c, c_far, smoothstep(572.0, 2478.0, dist) * 0.67);
	c = mix(c, mix(c_far,haze,.80), smoothstep(1750.0, 6500.0, dist));      // SCN-12：海平线化进天色，不留一条深线
	ALBEDO = vec3(0.0);
	EMISSION = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
