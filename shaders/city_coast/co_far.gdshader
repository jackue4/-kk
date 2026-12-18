// 涩谷海岸（CO-01）手机档的远景：镜头只看得到几百米（PF-93），再远的山、海岸和城市轮廓由这一张网格（1 次绘制、约 2 万三角）补上。
// 顶点超出视距的部分沿视线压进视距最后一小段（保持远近次序，屏幕上位置不变；远处的海另外压在 0.998，永远垫在它后面），颜色自己往天际色里收，不吃引擎的雾。
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform float cam_far = 700.0;
uniform vec3 haze = vec3(0.74, 0.88, 0.99);
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.3);
uniform vec3 c_lit = vec3(1.0);                     // 受光 / 背光两档，跟着时辰走
uniform vec3 c_shade = vec3(0.62, 0.70, 0.90);
varying float v_d;
varying float v_lit;
void vertex() {
	vec3 p = VERTEX - CAMERA_POSITION_WORLD;
	float l = length(p);
	v_d = l;
	v_lit = step(0.12, dot(NORMAL, sun_dir));
	float l0 = cam_far * 0.915;
	if (l > l0) { VERTEX = CAMERA_POSITION_WORLD + p / l * (l0 + cam_far * 0.070 * (1.0 - l0 / l)); }
}
void fragment() {
	if (v_d < cam_far * 0.93) { discard; }
	vec3 c = COLOR.rgb * mix(c_shade, c_lit, v_lit);
	c = mix(c, haze, mix(0.36, 0.80, smoothstep(600.0, 3000.0, v_d)));
	ALBEDO = (srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c);
}
