// PF-182 弱显卡档：一栋楼里不变的量。完整楼网格在顶点段算一次传给片元，体素面的楼号要按像素查，只能在片元里算。
#ifndef DK_QUAD
varying flat vec4 v_la;
varying flat vec4 v_lc;
varying flat vec4 v_lg;
varying flat vec4 v_ls;
varying flat vec3 v_lr;
varying flat vec4 v_lt;
varying flat int v_lband;
#endif

float lite_h11(float n) { return fract(sin(n * 127.1) * 43758.5453); }

// a = (楼底, 层高, 样式, 种子)  c = (墙色, 楼高)  g = (玻璃色, 裙楼层数)  s = (上部选材, 底部选材, 屋面选材, 开间)  r = 屋面色
void lite_row(int id, out vec4 a, out vec4 c, out vec4 g, out vec4 s, out vec3 r) {
	int row = (id / 256) * 3;
	vec4 t0 = texelFetch(bdata, ivec2(id % 256, row), 0);
	vec4 t1 = texelFetch(bdata, ivec2(id % 256, row + 1), 0);
	float seed = t1.a;
	float high = t0.y - t0.x;
	int style = int(t0.w + 0.5);
	vec3 col = cel_pop(t1.rgb, pop_b, pop_s);
	col = mix(col, vec3(0.98, 0.95, 0.90), 0.34 * m_fresh);
	a = vec4(t0.x, max(t0.z, 3.0), t0.w, seed);
	c = vec4(col, high);
	float pod = cu_on > 0.5 ? cu_podium(high, seed) : 0.0;
	g = vec4(m_glass_flat.rgb * mix(vec3(1.0), cu_glass_hue(seed), 0.85 * cu_on), pod);
	// 与 hb_skin 同一张选材表
	int key = int(mod(floor(seed * 255.0 + 0.5) * 11.0 + float(style) * 5.0, 16.0));
	int slot = hb_facing(key);
	if (style == 0 || style == 4) { slot = key < 8 ? 11 : 54; }
	if (style == 2 && key > 9) { slot = key < 13 ? 4 : 9; }
	int foot = slot;
	if (pod > 0.5) {
		foot = key < 10 ? 12 : (key < 14 ? 50 : 14);
	}
	if (high < 21.0) {
		if (key < 5) { slot = 5; }
		else if (key < 9) { slot = 6; }
		else if (key == 15) { slot = 49; }
	}
	float q = lite_h11(seed * 19.0);
	int cap = q < 0.33 ? 61 : (q < 0.66 ? 53 : (q < 0.88 ? 3 : 38));
	float bay = style == 0 || style == 4 ? 1.5 : (style == 2 ? 1.8 : (style == 3 ? 2.4 : mix(2.6, 3.6, lite_h11(seed * 3.0))));
	s = vec4(float(slot), float(foot), float(cap), bay);
	r = q < 0.35 ? vec3(0.50, 0.58, 0.54) : (q < 0.7 ? vec3(0.66, 0.66, 0.64) : vec3(0.58, 0.56, 0.55));
	r = mix(r, q < 0.30 ? vec3(0.79, 0.86, 0.82) : (q < 0.62 ? vec3(0.87, 0.88, 0.89) : (q < 0.84 ? vec3(0.90, 0.85, 0.78) : vec3(0.81, 0.85, 0.88))), m_fresh);
	r = mix(r, col, 0.15);
	if (cu_on > 0.5) {
		r = mix(r, cu_accent(seed) * 0.55 + 0.45, step(0.78, cu_h1(seed * 19.7)) * 0.45);
	}
	if (hb_center_on > 0.5) {
		float kind = fract(seed * 91.42807 + 0.056);
		r *= kind < 0.174 ? vec3(0.86, 0.93, 1.0) : (kind < 0.335 ? vec3(0.88, 0.965, 0.96) :
			(kind < 0.52 ? vec3(1.0, 0.94, 0.885) : (kind < 0.73 ? vec3(0.93, 0.95, 0.97) : vec3(1.0, 0.985, 0.95))));
	}
}

// 一面外墙上不变的两样：女儿墙的颜色（rgb）、这个朝向深浅差多少（a）
vec4 lite_trim(vec4 a, vec4 c, vec3 n) {
	int style = int(a.z + 0.5);
	vec3 cap = style == 0 || style == 4 ? vec3(0.84, 0.87, 0.90) : mix(c.rgb, cu_accent(a.w), step(0.35, cu_h1(a.w * 11.3)) * 0.55);
	return vec4(cap, mix(0.95, 1.04, cu_h1(floor(n.x * 2.0 + 0.5) * 3.0 + floor(n.z * 2.0 + 0.5) * 7.0 + a.w * 17.0)));
}

// 低 8 位：这栋楼的沿街四边在楼表第几行；往上：店面地坪最多抬高几分米（0 = 平地，片元里不用再查，SCN-11）
int lite_band(int id) {
	float rise = texelFetch(bdata, ivec2(id % 256, (id / 256) * 3 + 2), 0).a;
	return textureSize(bdata, 0).y * 3 / 4 + id / 256 + (int(ceil(rise * 10.0)) << 8);
}
