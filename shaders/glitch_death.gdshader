shader_type spatial;
// 2026-12-15 死亡表现「彩色闪烁 + 电子分解消融」（scripts/glitch_death.gd 推参数）。照负责人给的参考录屏：
// 尸身整个变成不受光的纯色剪影，每一拍换一种颜色（黄 / 品红 / 青蓝 / 深靛）；身上横着几条另一种颜色的条带，
// 一部分横条整条往旁边错开（信号干扰）；然后按方块一块块缺掉，直到没了。
// 颜色、拍子都由脚本推（col_a / col_b / tick），这里只管：条带归哪种颜色、哪几条错位、哪些方块已经缺了。
// 整套当 material_override 用（盖掉原贴图、描边、受击叠加层）。
// 同日第二版（负责人：「最后消融成像素特效的表现 3d 感再强一点」）：开始缺块以后剪影不再是一张平片 ——
//   1 按面的朝向分明暗（顶面提亮、侧面两档、底面压暗），再按方块格画出格线，身子看着是一堆立方体垒的；
//   2 快要缺掉的那一格先整格往外往上顶出去（同一格的顶点挪同样多，像一块块从身上崩开），再没。
render_mode unshaded, cull_disabled, shadows_disabled, world_vertex_coords;

uniform vec3 col_a : source_color = vec3(1.0, 0.94, 0.12);
uniform vec3 col_b : source_color = vec3(1.0, 0.12, 0.35);
uniform float prog = 0.0;        // 0 → 1：前一小段只闪不缺，之后越缺越多
uniform float tick = 0.0;        // 第几拍（整数）：换拍时条带和错位重新洗
uniform float seed = 0.0;        // 每只怪不一样（整数）
uniform float gone = 0.0;        // 1 = 这一拍整身不画（参考里隔几拍会空一帧）
uniform float cell = 0.16;       // 缺块的小方块边长（米）
uniform float band = 0.2;        // 条带高度（米）
uniform float shove = 0.3;       // 横条最多错开多远（米）
uniform float eat_from = 0.2;    // prog 到这里才开始缺
uniform float pop = 0.0;         // 快缺掉的格子往外顶出去几格远。默认关：试过 0.9 / 2.2，顶点跟着格子挪会把三角面拉成一堆尖刺，不像方块；立体感交给明暗 + 格线 + 崩出来的立方体
uniform float depth = 1.0;       // 立体感（明暗 + 格线）给多少：0 = 第一版的纯平剪影
uniform vec3 origin = vec3(0.0); // 脚底的世界坐标
uniform float height = 1.8;      // 头顶离脚底多高

varying vec3 wp;
varying vec3 wn;

// 整数哈希（两档渲染器结果一致，不用 sin）
float hash3(vec3 p) {
	ivec3 i = ivec3(floor(p));
	uint n = uint(i.x) * 1597334673u ^ uint(i.y) * 3812015801u ^ uint(i.z) * 2798796415u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	n = (n ^ (n >> 13u)) * 3266489917u;
	n ^= n >> 16u;
	return float(n & 65535u) / 65535.0;
}

float eat() {
	return clamp((prog - eat_from) / (1.0 - eat_from), 0.0, 1.0);
}

// 这一格什么时候缺（0 ~ 1，和 eat() * 1.08 比）：大块套小块，大块决定哪一片先没，小块让边缘是锯齿状的方格
float cell_at(vec3 p) {
	vec3 c1 = floor(p / cell);
	vec3 c2 = floor(p / (cell * 2.7));
	return mix(hash3(c2 + vec3(seed, 0.0, 0.0)), hash3(c1 + vec3(0.0, seed, 0.0)), 0.42);
}

void vertex() {
	wp = VERTEX - origin;
	wn = NORMAL;
	vec3 add = vec3(0.0);
	// 崩开：这一格离缺掉还差不到 0.22 时开始整格往外（离身体中轴的方向）+ 往上顶
	float e = eat() * 1.08;
	vec3 cc = (floor(wp / cell) + 0.5) * cell;
	float left = cell_at(wp) - e;
	float k = clamp(1.0 - left / 0.22, 0.0, 1.0) * step(0.001, e);
	vec3 out_d = cc - vec3(0.0, height * 0.45, 0.0);
	out_d = normalize(out_d + vec3(0.0001, 0.3 * height * 0.1, 0.0));
	out_d += (vec3(hash3(cc * 31.0 + seed), hash3(cc * 17.0 - seed), hash3(cc * 53.0 + 7.0)) - 0.5) * 0.9;
	add += out_d * k * k * pop * cell + vec3(0.0, k * k * cell * 0.4, 0.0);
	// 横条错位：按高度分条，这一拍抽中的条沿屏幕左右方向整条挪开；越到后面抽中的越多
	float row = floor(wp.y / band);
	float pick = hash3(vec3(row, tick, seed));
	float on = step(1.0 - (0.16 + 0.3 * prog), pick);
	float amt = (hash3(vec3(row, tick + 37.0, seed)) - 0.5) * 2.0 * shove * on;
	add += normalize(INV_VIEW_MATRIX[0].xyz) * amt;
	VERTEX += add;
}

void fragment() {
	if (gone > 0.5) {
		discard;
	}
	float e = eat();
	// 缺块：每拍再随机多缺几格
	vec3 c1 = floor(wp / cell);
	float flick = hash3(c1 + vec3(tick, seed, tick)) * 0.14 * step(0.001, e);
	if (cell_at(wp) - flick < e * 1.08) {
		discard;
	}
	// 条带：大部分是主色，抽中的条是副色；条带的位置每拍上下跳一下
	float row = floor(wp.y / band + hash3(vec3(tick, seed, 5.0)) * 3.0);
	float rr = hash3(vec3(row, tick, seed + 11.0));
	vec3 c = mix(col_a, col_b, step(0.7, rr));
	// 立体感：开始缺块以后才慢慢给（开头那几拍要的是参考里那种纯平的剪影）
	float k3 = smoothstep(0.0, 0.3, e) * depth;
	vec3 n = normalize(wn);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 an = abs(n);
	float tone = 0.78;
	vec3 dom = vec3(0.0, 0.0, 1.0);
	if (an.y >= an.x && an.y >= an.z) {
		tone = n.y > 0.0 ? 1.0 : 0.45;
		dom = vec3(0.0, 1.0, 0.0);
		c = mix(c, vec3(1.0), 0.32 * k3 * step(0.0, n.y));
	} else if (an.x >= an.z) {
		tone = 0.6;
		dom = vec3(1.0, 0.0, 0.0);
	}
	vec3 f = abs(fract(wp / cell) - 0.5) * 2.0 * (1.0 - dom);
	float line = step(0.86, max(f.x, max(f.y, f.z)));
	ALBEDO = c * mix(1.0, tone * mix(1.0, 0.55, line), k3);
}
