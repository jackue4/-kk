shader_type spatial;
// NY-01 纽约中城的地面：按烘好的地类图（content/map_nyc/data/*_cls.bin.gz）上色，走游戏的两段式三渲二光照。
// 核心区 1 米 RGBA：R 地类、G 到路沿的距离（128 = 路沿、路里更大、127 级 = 4 米）、B 草坪（0.5 = 草边，往里往外 1.5 米到头）、A 斑马线（见下面；G、B、A 由 _tasks/worlds/tools/road_edge.py 算）。
// 外圈 4 米 RG8：R 地类（255 = 数据外的衬底）、G 到路沿的距离（同上，127 级 = 6 米，照 smooth_tap 的取样解出来的，也是 road_edge.py 算）。
// 曼哈顿的样子：中性浅灰沥青、浅暖石人行道 + 一道细亮的路沿、白色斑马线、布莱恩特公园的草坪。
render_mode cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"

// 地类用 texelFetch 取（不过滤），覆盖率线性采样（同金门：别把同一张贴图绑两个 uniform，兼容渲染器过滤跟贴图走）
uniform sampler2D cls_l : filter_linear, repeat_disable;
uniform vec2 org = vec2(0.0);
uniform vec2 size_m = vec2(1024.0);
uniform bool core = true;
uniform bool srgb_in = true;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

// SCN-12：晴天的干净配色，都是平涂（路和人行道不再乘噪声）
const vec3 WALK = vec3(0.76, 0.75, 0.725);
const vec3 ASPH = vec3(0.459, 0.467, 0.49);
const vec3 KERB = vec3(0.86, 0.855, 0.835);
const vec3 PAINT = vec3(0.88, 0.88, 0.87);
const vec3 GRASS = vec3(0.51, 0.695, 0.335);
const vec3 GRASS_L = vec3(0.545, 0.725, 0.35);

varying vec3 v_wp;
varying vec3 v_n;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = NORMAL;
}

float fbm(vec2 p) {
	return texture(noise_tex, p * 0.031).r;
}

// G 通道的三次 B 样条取样：线性过滤取四下，街角是圆的、斜街没有折。road_edge.py 的 solve_texels() 就是照这个取法解每格的值，两边要一起改
float smooth_tap(vec2 uv, vec2 n) {
	vec2 q = uv * n - 0.5;
	vec2 i = floor(q);
	vec2 a = q - i;
	vec2 b = 1.0 - a;
	vec2 w1 = (4.0 + a * a * (3.0 * a - 6.0)) / 6.0;
	vec2 w3 = a * a * a / 6.0;
	vec2 g0 = b * b * b / 6.0 + w1;
	vec2 g1 = 1.0 - g0;
	vec2 p0 = (i - 0.5 + w1 / g0) / n;
	vec2 p1 = (i + 1.5 + w3 / g1) / n;
	return g0.y * (g0.x * textureLod(cls_l, p0, 0.0).g + g1.x * textureLod(cls_l, vec2(p1.x, p0.y), 0.0).g)
			+ g1.y * (g0.x * textureLod(cls_l, vec2(p0.x, p1.y), 0.0).g + g1.x * textureLod(cls_l, p1, 0.0).g);
}

void fragment() {
	vec2 uv = (v_wp.xz - org) / size_m;
	ivec2 tsz = textureSize(cls_l, 0);
	ivec2 tc = clamp(ivec2(floor(uv * vec2(tsz))), ivec2(0), tsz - 1);
	vec4 gc = texelFetch(cls_l, tc, 0);
	int cls = int(gc.r * 255.0 + 0.5);
	vec2 p = v_wp.xz;
	vec2 fw = max(fwidth(p), vec2(0.01));       // 一个像素盖多少米（x, z）
	float px = max(fw.x, fw.y);
	float slope = 1.0 - clamp(normalize(v_n).y, 0.0, 1.0);

	// 人行道的方砖缝（1.5 米一格、5 厘米宽），一个像素盖不住就淡掉，免得远处闪
	vec2 tl = abs(fract(p / 1.5) - 0.5);
	float joint = (0.5 - max(tl.x, tl.y)) * 1.5;
	vec3 col = WALK * (1.0 - 0.05 * clamp((0.025 - joint) / px + 0.5, 0.0, 1.0) * (1.0 - smoothstep(0.05, 0.18, px)));
	if (cls == 1) col = vec3(0.30, 0.56, 0.74);

	// SCN-12 路沿：G 是照路的中心线算好的距离，sd = 离路沿的米数（路里为正），路沿和路面都按像素大小收边。
	// 核心区 1 米一格，线性取一次就是一条直线；像素宽度封顶在量程以内，不然远处整片都蒙上半层路面色
	float reach = core ? 4.0 : 6.0;
	vec4 g = textureLod(cls_l, uv, 0.0);
	float sd = (g.g * 255.0 - 128.0) / 127.0 * reach;
	float aa = min(px, 1.8 * reach);
	if (!core) {
		// 外圈 4 米一格：贴着路沿、又看得清的地方才多取四下
		if (abs(sd) < 3.0 && px < 1.5) sd = (smooth_tap(uv, vec2(tsz)) * 255.0 - 128.0) / 127.0 * reach;
		// 大块绿地两档平涂；数据外的衬底：只给远处看，浅灰街区 + 淡淡的方格路网（和 bake 补的远处楼同一套街区：东西 250 × 南北 80）+ 几块绿
		float n = fbm(p * 0.02 + 11.0);
		if (cls == 2) col = mix(GRASS, GRASS_L, step(0.5, n));
		else if (cls == 7) col = vec3(0.36, 0.55, 0.29);
		else if (cls == 8) col = vec3(0.88, 0.83, 0.67);
		else if (cls == 4) col = vec3(0.58, 0.56, 0.54);
		else if (cls == 255) {
			vec2 bk = abs(fract(p / vec2(250.0, 80.0)) - 0.5);
			float grid = step(0.44, bk.x) + step(0.39, bk.y);
			float keep = 1.0 - smoothstep(3.0, 16.0, px);      // 再远一个像素盖好几条路，路网和绿块收掉，不闪
			vec3 far_city = mix(vec3(0.72, 0.73, 0.75), vec3(0.60, 0.61, 0.64), clamp(grid, 0.0, 1.0) * 0.8 * keep);
			col = mix(far_city, GRASS, step(0.68, n) * keep);
		}
	}
	aa = max(aa, 0.02);
	float rd = clamp(sd / aa + 0.5, 0.0, 1.0);
	col = mix(col, KERB, clamp((sd + 0.3) / aa + 0.5, 0.0, 1.0) - rd);
	col = mix(col, ASPH, rd);
	if (core) {
		// 草地最后盖上去，外面留一圈浅色的边；离路沿 1.2 米以内不长草（2 米宽的分车带整条是铺地）
		float gw = clamp(px * 0.33, 0.03, 0.4);
		float off = clamp((-1.2 - sd) / aa + 0.5, 0.0, 1.0);
		col = mix(col, KERB, smoothstep(0.36 - gw, 0.36 + gw, g.b) * off);
		col = mix(col, GRASS, smoothstep(0.5 - gw, 0.5 + gw, g.b) * off);
		// 斑马线：A = ±（到线框的距离 + 1.5 米），128 = 没有。正 = 白条沿 x 排（横穿大道），负 = 沿 z 排（横穿横街）；
		// 0.6 米白条、1.2 米一周期。百老汇是斜的，条子按离它中线的距离排
		float zc = (g.a * 255.0 - 128.0) / 127.0 * 4.0;
		if (abs(zc) > 1.2) {
			float bu = dot(p - vec2(-422.3, 128.6), p.y < 128.6 ? vec2(0.9655, -0.2605) : vec2(0.9298, -0.3680));
			float s = zc < 0.0 ? p.y : (abs(bu) < 12.0 && p.y < 330.0 ? bu : p.x);
			float bar = clamp((0.3 - abs(fract(s / 1.2) - 0.5) * 1.2) / aa + 0.5, 0.0, 1.0);
			bar *= clamp((abs(zc) - 1.5) / aa + 0.5, 0.0, 1.0) * clamp((sd - 0.35) / aa + 0.5, 0.0, 1.0);
			col = mix(col, PAINT, bar);
		}
	}
	// 陡坡（公园里的岩石、坡道边）：灰岩
	float rk = smoothstep(0.38, 0.44, slope);
	col = mix(col, vec3(0.62, 0.60, 0.58), rk * step(float(cls), 7.5) * (1.0 - rd));
	// 内陆的水（中央公园的湖）：海拔高于 2 米的水
	if (cls == 1 && v_wp.y > 2.0) {
		col = vec3(0.28, 0.60, 0.80);
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
