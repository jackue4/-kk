// 破空气浪圈：一张垂直于飞行方向的圆片，套着五圈断断续续的弧线 —— col_a（墨黑）为主、夹几道 col_b（本色），
// 每段弧两头尖、粗细不一，各圈错着转。脚本把片从小放到大、age 0→1 淡掉。一串叠起来就是「空气被劈开」的隧道。
// 不读屏幕、不查贴图。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 col_a : source_color = vec3(0.02, 0.0, 0.02);
uniform vec3 col_b : source_color = vec3(0.55, 0.02, 0.04);
uniform float age = 0.0;
uniform float seed = 0.0;
uniform float alpha = 1.0;

float hash(float n) {
	return fract(sin(n * 78.233 + seed * 12.9898) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) / 6.28318 + 0.5;
	float rr = (r - 0.38) / 0.6 * 5.0;
	float idx = floor(rr);
	float f = fract(rr);
	float h = hash(idx + 1.0);
	float segs = 3.0 + floor(h * 4.0);
	float aa = fract(a + h * 3.7 + age * (h - 0.5) * 0.7);
	float seg = floor(aa * segs);
	float sa = fract(aa * segs);
	float hs = hash(idx * 7.3 + seg * 1.9 + 5.0);
	float on = step(0.3, hs);
	float taper = smoothstep(0.0, 0.3, sa) * (1.0 - smoothstep(0.55, 1.0, sa));
	float w = (0.1 + 0.28 * hash(idx * 3.1 + seg + 9.0)) * taper;
	float line = (1.0 - smoothstep(w * 0.5, w * 0.5 + 0.07, abs(f - 0.5))) * on * step(0.02, taper);
	line *= step(0.38, r) * (1.0 - smoothstep(0.94, 0.98, r));
	ALBEDO = mix(col_a, col_b, step(0.72, hash(idx * 1.7 + seg * 0.31 + 2.0)));
	ALPHA = clamp(line * alpha * (1.0 - age * age), 0.0, 1.0);
}
