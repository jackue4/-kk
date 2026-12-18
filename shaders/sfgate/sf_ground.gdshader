shader_type spatial;
// SF-01 金门大桥关卡的地面：按烘好的地类图（content/map_sfgate/data/*_cls.bin.gz）上色，走游戏的两段式三渲二光照。
// 核心区 1 米 RGBA（R 地类、G 道路覆盖、B 绿地 + 树林覆盖、A 沙滩覆盖），远景 4 米 L8（只有地类）。
// 金门两岸的样子：Presidio 北坡是浅黄绿的草 + 柏树林，崖面是红褐色的蛇纹岩 / 砂岩，海边一条浅沙；路是中深灰沥青。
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
	vec4 g = texture(cls_l, uv);
	ivec2 tsz = textureSize(cls_l, 0);
	int cls = int(texelFetch(cls_l, clamp(ivec2(floor(uv * vec2(tsz))), ivec2(0), tsz - 1), 0).r * 255.0 + 0.5);
	vec2 p = v_wp.xz;
	float slope = 1.0 - clamp(normalize(v_n).y, 0.0, 1.0);
	float big = fbm(p * 0.02);

	// 底色：空地 = 干草坡（加州夏天的金黄绿）
	vec3 dry = mix(vec3(0.72, 0.70, 0.42), vec3(0.64, 0.66, 0.38), step(0.55, big));
	vec3 grass = mix(vec3(0.44, 0.64, 0.28), vec3(0.52, 0.70, 0.32), step(0.5, fbm(p * 0.08)));
	vec3 wood = vec3(0.26, 0.44, 0.24);
	vec3 sand = vec3(0.90, 0.84, 0.66);
	vec3 asph = vec3(0.36, 0.37, 0.40) * (0.96 + 0.05 * step(0.62, fbm(p * 0.05 + 7.0)));
	vec3 pave = vec3(0.70, 0.69, 0.66);
	vec3 rock = mix(vec3(0.62, 0.42, 0.32), vec3(0.54, 0.36, 0.30), step(0.5, fbm(vec2(p.x + p.y, v_wp.y) * 0.12)));
	vec3 col = dry;
	if (cls == 2) col = grass;
	else if (cls == 7) col = wood;
	else if (cls == 8) col = sand;
	else if (cls == 3) col = asph;
	else if (cls == 4) col = vec3(0.50, 0.47, 0.44);
	else if (cls == 6) col = pave;
	else if (cls == 1) col = mix(sand, vec3(0.55, 0.62, 0.58), 0.5);
	// 数据外的一圈衬底（烘焙时往南 / 往东接的 1.2 公里，只给远处看：城区没有到头，接着是 Golden Gate Park / Pacific Heights）：
	// 不按地类，铺浅灰的街区底 + 大块绿地
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		col = mix(pave * 0.92, grass, step(0.58, fbm(p * 0.012 + 11.0)));
	}
	if (core) {
		// 覆盖率按 0.5 切出圆滑的边：沥青路、草地、沙滩
		float aa = 0.08;
		float gr = smoothstep(0.5 - aa, 0.5 + aa, g.b);
		float sd = smoothstep(0.5 - aa, 0.5 + aa, g.a);
		float rd = smoothstep(0.5 - aa, 0.5 + aa, g.g);
		if (cls != 2 && cls != 7) col = mix(col, grass, gr);
		col = mix(col, sand, sd);
		// 路边一条浅色路肩
		float edge = smoothstep(0.22, 0.30, g.g) * (1.0 - smoothstep(0.42, 0.5, g.g));
		col = mix(col, pave, edge * 0.8);
		col = mix(col, asph, rd);
	}
	// 陡坡露岩（海边的红褐色崖）
	float rk = smoothstep(0.30, 0.36, slope);
	col = mix(col, rock, rk);
	// 水边一圈湿沙
	col = mix(col, sand * 0.85, (1.0 - smoothstep(0.4, 0.9, v_wp.y)) * (1.0 - rk) * step(float(cls), 6.5) * step(0.5, float(cls != 3)));
	// 内陆的水（Presidio 南边的 Mountain Lake 等，水面在海拔几十米，海面那张平面盖不到）：平涂湖蓝 + 一圈浅色岸
	if (cls == 1 && v_wp.y > 2.0) {
		col = vec3(0.28, 0.58, 0.78);
		rk = 0.0;
	}
	// 草地的硬边色块（平涂，不要渐变）
	col *= 1.0 - 0.06 * step(0.62, fbm(p * 0.035 + 3.0)) * (1.0 - rk);
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
