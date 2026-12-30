shader_type spatial;
// SF-01 金门大桥关卡的地面：按烘好的地类图（content/map_sfgate/data/*_cls.bin.gz）上色，走游戏的两段式三渲二光照。
// 核心区 1 米 RGBA（R 地类、G 到路沿的距离（128 = 路沿、路里更大、127 级 = 4 米，_tasks/worlds/tools/road_edge.py 算）、B 绿地 + 树林覆盖、A 沙滩覆盖），远景 4 米 L8（只有地类）。
// 金门两岸的样子：Presidio 北坡是浅黄绿的草 + 柏树林，崖面是红褐色的蛇纹岩 / 砂岩，海边一条浅沙；路是中性浅灰沥青，城区铺浅暖石。
render_mode cull_back;
#include "res://shaders/cel/cel_light.gdshaderinc"

// 地类图一张：地类用 texelFetch 取（不过滤），覆盖率线性采样。
// 别用「同一张贴图绑两个 uniform、一个最近邻一个线性」：兼容渲染器（网页 / 手机）过滤方式跟着贴图走不跟 uniform，
// 地类会被线性插值，路（3）和楼（6）之间插出 1（水）→ 路边一条湖蓝
uniform sampler2D cls_l : filter_linear, repeat_disable;
uniform vec2 org = vec2(0.0);       // 贴图左上角的关卡坐标
uniform vec2 size_m = vec2(1024.0);  // 贴图覆盖多少米（x, z）
uniform bool core = true;           // 核心区（有覆盖率通道）
uniform bool srgb_in = true;

// SCN-12：和纽约（ny_ground）同一套晴天配色；ASPH 和 sf_bridge.gd 的 ROAD 同色
const vec3 PAVE = vec3(0.76, 0.75, 0.725);
const vec3 ASPH = vec3(0.459, 0.467, 0.49);
const vec3 KERB = vec3(0.86, 0.855, 0.835);

varying vec3 v_wp;
varying vec3 v_n;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = NORMAL;
}

// 噪声查烘好的贴图（手机档满屏着色器别现算噪声：见 docs 09 踩坑 / mobile-fullscreen-shader-cost）
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
float fbm(vec2 p) {
	return texture(noise_tex, p * 0.031).r;
}

void fragment() {
	vec2 uv = (v_wp.xz - org) / size_m;
	ivec2 tsz = textureSize(cls_l, 0);
	int cls = int(texelFetch(cls_l, clamp(ivec2(floor(uv * vec2(tsz))), ivec2(0), tsz - 1), 0).r * 255.0 + 0.5);
	vec2 p = v_wp.xz;
	vec2 fw = max(fwidth(p), vec2(0.01));       // 一个像素盖多少米（x, z）
	float px = max(fw.x, fw.y);
	float slope = 1.0 - clamp(normalize(v_n).y, 0.0, 1.0);
	float big = fbm(p * 0.05);

	// 城区（Presidio 南墙以南 + 东边 Pacific Heights 那一条）：房子之间的空地就是人行道和院子，铺浅暖石；
	// 原来一律当干草坡，街两边全是橄榄色的泥地。界线照 mid_cls 里公园和街区的分界量的
	bool town = p.y > min(2540.0, 2693.0 - 0.266 * p.x) || (p.x > 2560.0 && p.y > 420.0);
	// 铺地的方砖缝（1.5 米一格、5 厘米宽），一个像素盖不住就淡掉
	vec2 tl = abs(fract(p / 1.5) - 0.5);
	float joint = (0.5 - max(tl.x, tl.y)) * 1.5;
	vec3 pave = PAVE * (1.0 - 0.05 * clamp((0.025 - joint) / px + 0.5, 0.0, 1.0) * (1.0 - smoothstep(0.05, 0.18, px)));
	// 城外的空地 = 干草坡（加州夏天的金色）
	vec3 dry = mix(vec3(0.80, 0.76, 0.50), vec3(0.72, 0.74, 0.46), step(0.55, big));
	vec3 grass = mix(vec3(0.51, 0.695, 0.335), vec3(0.545, 0.725, 0.35), step(0.5, big));
	vec3 wood = vec3(0.36, 0.55, 0.29);
	vec3 sand = vec3(0.88, 0.83, 0.67);
	vec3 rock = mix(vec3(0.62, 0.42, 0.32), vec3(0.54, 0.36, 0.30), step(0.5, fbm(vec2(p.x + p.y, v_wp.y) * 0.12)));
	vec3 col = pave;
	if (cls == 0 && !town) col = dry;
	else if (cls == 2) col = grass;
	else if (cls == 7) col = wood;
	else if (cls == 8) col = sand;
	else if (cls == 3) col = core ? (town ? pave : grass) : ASPH;      // 核心区的路按 G 画，地类里多出来的一格按旁边的地
	else if (cls == 4) col = vec3(0.58, 0.56, 0.54);
	else if (cls == 1) col = mix(sand, vec3(0.55, 0.62, 0.58), 0.5);
	// 数据外的一圈衬底（烘焙时往南 / 往东接的 1.2 公里，只给远处看：城区没有到头，接着是 Golden Gate Park / Pacific Heights）：
	// 不按地类，SCN-12：淡草绿的缓坡，两档靠近、边界化开，远看不是一片灰
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		col = mix(mix(PAVE, grass, 0.55), mix(PAVE, grass, 0.78), smoothstep(0.42, 0.62, big));
	}
	float way = 0.0;      // 路面 + 路肩盖住多少
	if (core) {
		// 覆盖率按 0.5 切出圆滑的边：草地、沙滩
		vec4 g = textureLod(cls_l, uv, 0.0);
		float gw = clamp(fwidth(g.b), 0.05, 0.4);
		bool green = cls == 2 || cls == 7;
		col = mix(green && town ? pave : col, cls == 7 ? wood : grass, smoothstep(0.5 - gw, 0.5 + gw, g.b));
		col = mix(col, sand, smoothstep(0.42, 0.58, g.a));
		// SCN-12 路沿：G 是照路的中心线算好的准确距离，线性取一次就是一条顺的线
		float sd = (g.g * 255.0 - 128.0) / 127.0 * 4.0;
		float aa = px;
		float kerb = town ? 0.2 : 0.0;                   // 路沿宽多少米；城外的路两边是沙砾路肩，没有路沿
		// 城外：0.9 米路肩和公园小径都是一条浅沙砾色（小径的值最大 -0.25；road_edge.py 的 SHOULDER 要和这里的 0.9 一致）
		way = clamp((sd + 0.9) / max(aa, 0.02) + 0.5, 0.0, 1.0);
		if (!town) col = mix(col, vec3(0.78, 0.75, 0.66), way);
		aa = max(aa, 0.02);
		float rd = clamp(sd / aa + 0.5, 0.0, 1.0);
		col = mix(col, KERB, clamp((sd + kerb) / aa + 0.5, 0.0, 1.0) - rd);
		col = mix(col, ASPH, rd);
	}
	// 陡坡露岩（海边的红褐色崖）
	float rk = smoothstep(0.30, 0.36, slope);
	col = mix(col, rock, rk);
	// 水边一圈湿沙
	col = mix(col, sand * 0.85, (1.0 - smoothstep(0.4, 0.9, v_wp.y)) * (1.0 - rk) * step(float(cls), 6.5) * step(0.5, float(cls != 3)));
	// 内陆的水（Presidio 南边的 Mountain Lake 等，水面在海拔几十米，海面那张平面盖不到）：平涂湖蓝 + 一圈浅色岸
	if (cls == 1 && v_wp.y > 2.0) {
		// SCN-12：一两格宽的小溪在栅格上是一串锯齿，当草地画；水不盖到路上（路在涵洞上面过）
		ivec2 tc = ivec2(floor(uv * vec2(tsz)));
		int wide = 0;
		for (int k = 0; k < 4; k++) {
			ivec2 q = clamp(tc + ivec2(k == 0 ? 3 : (k == 1 ? -3 : 0), k == 2 ? 3 : (k == 3 ? -3 : 0)), ivec2(0), tsz - 1);
			wide += abs(texelFetch(cls_l, q, 0).r * 255.0 - 1.0) < 0.5 ? 1 : 0;
		}
		col = mix(wide > 2 ? vec3(0.28, 0.58, 0.78) : grass, col, way);
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
