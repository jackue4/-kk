// 手机档的速度感叠层（桌面档见 speed_blur.gdshader）：只画速度线 + 暗角，直接叠在画面上。
// 不读屏幕：不触发整屏拷贝，也没有逐像素的多次采样（桌面档的径向拖影每像素要采 36 次，手机上一开就掉帧）。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float strength = 0.0;
uniform vec2 center = vec2(0.5, 0.5);
uniform vec4 tint : source_color = vec4(1.0);
uniform float rush = 0.0;      // 突进 / 击飞的速度线
uniform float drive = 0.0;     // 开车（2026-12-17 VS-01，vh_cam.gd 写）：往外流的速度丝 + 边上压暗一点；手机档读不了屏幕，拖影感全靠这一层

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 开车的速度丝（2026-12-17 VS-01）：按方向分成一圈细道，其中一部分道上有一截「头亮尾淡」的丝从里往外流；越快越密、越长
float drive_streak(vec2 q, float r, float k) {
	float a = atan(q.y, q.x) * 0.15915494 + 0.5;
	float lanes = 170.0;
	float id = floor(a * lanes);
	float f = fract(a * lanes);
	float h = hash(vec2(id, 7.13));
	float on = step(0.62 - 0.30 * clamp(k, 0.0, 1.0), hash(vec2(id, 3.71)));
	float w = 1.0 - smoothstep(0.03, 0.10 + 0.08 * h, abs(f - 0.5));
	float len = 0.16 + 0.30 * h + 0.18 * k;
	float ph = fract(r * (0.9 + 0.8 * h) - TIME * (1.4 + 2.4 * h) * (0.6 + 0.7 * k) + h * 17.0);
	float dash = smoothstep(0.0, len, ph) * (1.0 - smoothstep(len - 0.03, len, ph));
	return w * dash * on * smoothstep(0.26, 0.80, r);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 da = (SCREEN_UV - center) * vec2(aspect, 1.0);
	float r = length(da);
	vec2 q = da / max(r, 1e-4);
	float ln = vnoise(q * 46.0 + floor(TIME * 24.0) * 3.7);
	float lines = smoothstep(0.88, 1.0, ln) * smoothstep(0.5, 1.0, r) * clamp(strength - 0.25, 0.0, 1.0);
	vec3 add = tint.rgb * lines * 0.14;
	if (rush > 0.001) {
		float rl = vnoise(q * 70.0 + floor(TIME * 30.0) * 5.3);
		float rlines = smoothstep(0.8, 1.0, rl) * smoothstep(0.22, 0.75, r) * rush;
		add += mix(vec3(1.0), tint.rgb, 0.35) * rlines * 0.5;
	}
	float dk = clamp(drive, 0.0, 1.3);
	if (dk > 0.001) {
		add += mix(vec3(1.0), tint.rgb, 0.25) * drive_streak(q, r, dk) * 0.42 * min(dk, 1.0);
	}
	// 预乘混合：rgb 是加上去的线，alpha 是把原画面压暗多少（暗角）
	COLOR = vec4(add, strength * (0.22 + 0.12 * dk) * smoothstep(0.45, 1.1, r));
}
