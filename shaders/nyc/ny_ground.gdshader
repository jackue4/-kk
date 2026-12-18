shader_type spatial;
// NY-01 纽约中城的地面：按烘好的地类图（content/map_nyc/data/*_cls.bin.gz）上色，走游戏的两段式三渲二光照。
// 核心区 1 米 RGBA：R 地类、G 道路覆盖率、B 绿地覆盖率、A 斑马线（128 = 条纹沿 x 交替：横穿大道；255 = 沿 z 交替：横穿横街）。
// 外圈 4 米 L8（只有地类；255 = 数据外的衬底）。
// 曼哈顿的样子：深蓝灰沥青、浅灰水泥人行道 + 一道亮的路沿、白色斑马线、布莱恩特公园的草坪。
render_mode cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"

// 地类用 texelFetch 取（不过滤），覆盖率线性采样（同金门：别把同一张贴图绑两个 uniform，兼容渲染器过滤跟贴图走）
uniform sampler2D cls_l : filter_linear, repeat_disable;
uniform vec2 org = vec2(0.0);
uniform vec2 size_m = vec2(1024.0);
uniform bool core = true;
uniform bool srgb_in = true;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_wp;
varying vec3 v_n;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = NORMAL;
}

float fbm(vec2 p) {
	return texture(noise_tex, p * 0.031).r;
}

void fragment() {
	vec2 uv = (v_wp.xz - org) / size_m;
	vec4 g = texture(cls_l, uv);
	ivec2 tsz = textureSize(cls_l, 0);
	ivec2 tc = clamp(ivec2(floor(uv * vec2(tsz))), ivec2(0), tsz - 1);
	vec4 gc = texelFetch(cls_l, tc, 0);
	int cls = int(gc.r * 255.0 + 0.5);
	vec2 p = v_wp.xz;
	float slope = 1.0 - clamp(normalize(v_n).y, 0.0, 1.0);

	vec3 walk = vec3(0.84, 0.83, 0.80) * (0.97 + 0.03 * step(0.5, fbm(p * 0.9)));
	// 人行道的方砖缝（1.5 米一格，细线）
	vec2 tl = abs(fract(p / 1.5) - 0.5);
	walk *= 1.0 - 0.06 * step(0.47, max(tl.x, tl.y));
	vec3 asph = vec3(0.32, 0.33, 0.39) * (0.97 + 0.04 * step(0.6, fbm(p * 0.05 + 7.0)));
	vec3 grass = mix(vec3(0.46, 0.72, 0.32), vec3(0.52, 0.77, 0.36), step(0.5, fbm(p * 0.08)));
	vec3 wood = vec3(0.30, 0.52, 0.28);
	vec3 rail = vec3(0.47, 0.44, 0.42);
	vec3 sand = vec3(0.90, 0.84, 0.66);
	vec3 col = walk;
	if (cls == 2) col = grass;
	else if (cls == 7) col = wood;
	else if (cls == 8) col = sand;
	else if (cls == 3) col = asph;
	else if (cls == 4) col = rail;
	else if (cls == 1) col = vec3(0.30, 0.56, 0.74);
	else if (cls == 6) col = walk * 0.92;
	if (cls == 255) {
		// 数据外的衬底：只给远处看 —— 偏冷的灰蓝街区底（远处的城）+ 淡淡的方格路网（和 bake 补的远处楼同一套街区：东西 250 × 南北 80）+ 几块绿
		vec2 bk = abs(fract(p / vec2(250.0, 80.0)) - 0.5);
		float grid = step(0.44, bk.x) + step(0.39, bk.y);
		vec3 far_city = mix(vec3(0.66, 0.68, 0.75), vec3(0.56, 0.58, 0.66), clamp(grid, 0.0, 1.0) * 0.8);
		col = mix(far_city, grass * 0.85, step(0.68, fbm(p * 0.012 + 11.0)));
	}
	if (core) {
		float aa = 0.08;
		float rd = smoothstep(0.5 - aa, 0.5 + aa, g.g);
		float gr = smoothstep(0.5 - aa, 0.5 + aa, g.b);
		if (cls != 2 && cls != 7 && cls != 3) col = mix(col, grass, gr);
		// 路沿：路和人行道交界一道亮线
		float curb = smoothstep(0.30, 0.38, g.g) * (1.0 - smoothstep(0.46, 0.52, g.g));
		col = mix(col, asph, rd);
		col = mix(col, vec3(0.93, 0.92, 0.90), curb * 0.9);
		// 斑马线：0.6 米白条、1.2 米一周期
		int cw = int(gc.a * 255.0 + 0.5);
		if (cls == 3 && cw > 0) {
			float s = cw > 200 ? p.y : p.x;
			col = mix(col, vec3(0.96, 0.96, 0.95), step(0.5, fract(s / 1.2)));
		}
	}
	// 陡坡（公园里的岩石、坡道边）：灰岩
	float rk = smoothstep(0.38, 0.44, slope);
	col = mix(col, vec3(0.62, 0.60, 0.58), rk * step(float(cls), 7.5) * (cls == 3 ? 0.0 : 1.0));
	// 内陆的水（中央公园的湖）：海拔高于 2 米的水
	if (cls == 1 && v_wp.y > 2.0) {
		col = vec3(0.28, 0.60, 0.80);
	}
	col *= 1.0 - 0.05 * step(0.64, fbm(p * 0.035 + 3.0)) * float(cls == 2 || cls == 7);
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
