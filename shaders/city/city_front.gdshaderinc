// CL-01 沿街店面 / 窗户的手绘贴图（_tasks/city_life/front.py 画的，scripts/city_life/cl_life.gd 载好后经 city_mood 灌给所有楼体材质）。
// city_bldg.gdshader 和 city_bldg.gdshaderinc 共用这一份；没载好（front_on = 0）就走原来算出来的花纹。
// 16 层：0~11 店面，12~13 墙上的窗（每层 4 × 2 格），14 横向带窗，15 幕墙一格；A = 玻璃 / 店里（跟天色走、夜里亮灯），0 = 窗框和墙
uniform sampler2DArray front_t : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float front_on = 0.0;
uniform float front_glow = 0.30;          // 白天店里自己的亮度（背阴的街上也看得清橱窗）

// 一层里 4 × 2 格中的一格；f = 格内坐标（x 从左到右、y 从上到下）
vec4 front_cell(int layer, int i, vec2 f, vec2 dx, vec2 dy) {
	vec2 c = vec2(float(i % 4), float(i / 4));
	return textureGrad(front_t, vec3((c + clamp(f, vec2(0.006), vec2(0.994))) / vec2(4.0, 2.0), float(layer)), dx / vec2(4.0, 2.0), dy / vec2(4.0, 2.0));
}

// 夜里这一格窗亮多少（12-16 重做：原来三五格一组、一样亮，黄蓝两色连成大块，像迷彩）。返回 0 灭 ~ 1 最亮，lh = 这格的随机数（挑灯色用）。
// 一栋楼里五分之一的楼层在加班（亮得多），其余零星几扇；每扇亮度不一，大多是暗暗的一点，少数很亮。
// u = 横向米、w = 一格多宽、px = 一个像素盖多少米：一格不到两三个像素时换成四格一段，再远取平均，不闪
float win_hash(float c, float fi, float seed) { return fract(sin(dot(vec3(c, fi, seed * 91.7), vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float win_one(float h, float a) { float b = fract(h * 373.7); return step(h, a) * mix(0.22, 1.0, b * b); }
float win_lamp(float u, float w, float fi, float seed, float amount, float px, out float lh) {
	lh = win_hash(floor(u / w), fi, seed);
	if (amount < 0.001) {
		return 0.0;
	}
	float a = amount * mix(0.55, 2.4, step(0.80, win_hash(7.0, fi, seed + 0.37)));
	float k1 = smoothstep(0.30, 0.75, px / w);
	float k2 = smoothstep(0.35, 1.0, px / min(4.0 * w, 3.6));
	float near = win_one(lh, a);
	float mid = win_one(win_hash(floor(u / (4.0 * w)), fi, seed + 0.11), a) * 0.75;
	return mix(mix(near, mid, k1), amount * 0.40, k2);
}

// 灯在天花板上：一扇窗里上面亮、往下暗，不是一整块平的颜色
float win_fall(float y) { return mix(0.30, 1.0, smoothstep(0.05, 0.95, y)); }

// 玻璃跟着时辰的颜色走（m_glass_flat 白天约 0.62, 0.74, 0.90）；lh = 亮不亮灯的随机数
void front_put(vec4 t, vec4 flat_c, float lit, vec3 lamp, float win_glow, float day_glow, float k, inout vec3 alb, inout vec3 emit) {
	t.a = clamp((t.a - 0.2) / 0.8, 0.0, 1.0);          // 图里 A 最低留了 0.2
	vec3 day = t.rgb * mix(vec3(1.0), clamp(flat_c.rgb / vec3(0.62, 0.74, 0.90), vec3(0.25), vec3(1.25)), t.a * flat_c.a);
	float lum = dot(t.rgb, vec3(0.30, 0.59, 0.11));
	// lamp = 0：店面，保留橱窗自己的颜色（只压暗一点、带点暖）；否则是楼上的窗，按灯色染
	vec3 room = lamp.r < 0.01 ? t.rgb * vec3(0.86, 0.78, 0.68) : mix(lamp * (0.30 + 0.70 * lum), t.rgb * lamp, 0.45);
	float on = lit * t.a;
	alb = mix(alb, mix(day, room, 0.85 * on), k);
	emit = mix(emit, pow(room, vec3(2.2)) * win_glow * on + pow(day, vec3(2.2)) * day_glow * t.a * (1.0 - on), k);
}
