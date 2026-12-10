shader_type spatial;
// 涩谷关卡的地面：按烘好的地面图（city_data.gd 的 gmap）分沥青路 / 人行道砖 / 广场石板 / 草地 / 道砟，
// 路沿石按路面覆盖率（4 倍超采样烘的，线性插值后边缘是平滑的）画，楼脚按离楼距离压暗一圈。
render_mode cull_back;
// 12-09 晚起走游戏的两段式三渲二光照（同 city_bldg）：楼的投影是一整块干净的蓝紫，颜色是平涂的，所以细碎的噪声都收小了
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform sampler2D gmap : filter_linear, repeat_disable;
uniform sampler2D gcls : filter_nearest, repeat_disable;
uniform float half_n = 1024.0;
uniform float n_px = 2048.0;
uniform bool srgb_in = true;            // 同 city_bldg：手写颜色是 sRGB，Forward+ 转线性
// 12-09 晚循环世界：世界按 period 米首尾相接（0 = 不循环）。邻格的复制体（city_world._build_mirrors）节点在 ±period 外，
// 按节点位置（每块地面一个常数）折回那一格再查地面图 / 算花纹，接缝两边对得上；离镜头多远还是按真实位置 v_wp 算
uniform float period = 0.0;

varying vec3 v_wp;
varying vec2 v_off;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_off = vec2(0.0);
	if (period > 0.0) {
		vec2 np = MODEL_MATRIX[3].xz;
		v_off = (mod(np + period * 0.5, period) - period * 0.5) - np;
	}
}

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	return vnoise(p) * 0.5 + vnoise(p * 2.07 + 3.1) * 0.3 + vnoise(p * 4.3 + 7.7) * 0.2;
}
float band(float x, float w, float aa) {
	float d = min(x, 1.0 - x);
	return 1.0 - smoothstep(w - aa, w + aa, d);
}
// 砖缝（错缝）
float bricks(vec2 p, vec2 sz, float w) {
	vec2 t = p / sz;
	t.x += step(1.0, mod(floor(t.y), 2.0)) * 0.5;
	vec2 aa = fwidth(t);
	return max(band(fract(t.x), w / sz.x, aa.x), band(fract(t.y), w / sz.y, aa.y));
}

void fragment() {
	vec2 uv = (v_wp.xz + v_off + half_n) / n_px;
	vec4 g = texture(gmap, uv);
	int cls = int(texture(gcls, uv).r * 255.0 + 0.5);
	vec2 p = v_wp.xz + v_off;
	float cov = g.g;
	float aa = fwidth(cov) * 1.2 + 0.002;
	float road = smoothstep(0.5 - aa, 0.5 + aa, cov);
	// 路沿石：覆盖率 0.5 往外一小段
	float curb = smoothstep(0.5 - aa - 0.16, 0.5 - 0.10, cov) * (1.0 - smoothstep(0.5 - aa, 0.5, cov));
	float big = fbm(p * 0.045);
	vec3 col;
	float rough = 0.9;
	if (cls == 3) {
		col = mix(vec3(0.42, 0.62, 0.26), vec3(0.50, 0.68, 0.30), step(0.55, fbm(p * 0.3))) * (0.95 + 0.06 * vnoise(p * 3.0));
		rough = 1.0;
	} else if (cls == 4) {
		col = vec3(0.52, 0.49, 0.46) * (0.88 + 0.16 * step(0.5, vnoise(p * 4.0)));
	} else if (cls == 5) {
		col = vec3(0.25, 0.35, 0.42);
		rough = 0.1;
	} else if (cls == 2) {
		// 人行道：录像里路口四角是深的砖红色铺装（一块块错缝），偶尔夹一块偏褐 / 偏灰的，旧的地方暗一点
		float b = bricks(p, vec2(0.3, 0.15), 0.008);
		vec2 cell = floor(vec2(p.x / 0.3 + step(1.0, mod(floor(p.y / 0.15), 2.0)) * 0.5, p.y / 0.15));
		float hv = h21(cell);
		vec3 red = vec3(0.66, 0.34, 0.29);
		vec3 brown = vec3(0.62, 0.42, 0.33);
		vec3 grey = vec3(0.62, 0.60, 0.59);
		col = mix(red, brown, step(0.72, hv));
		col = mix(col, grey, step(0.94, hv) + step(0.80, fbm(p * 0.05 + 4.0)) * 0.5);
		col *= 0.94 + 0.07 * h21(cell + 7.0);
		col *= 1.0 - 0.14 * b;
		col *= 0.96 + 0.05 * big;
	} else {
		// 广场 / 步行街：灰石板（八公口那片），石缝明显
		float b = bricks(p, vec2(0.6, 0.3), 0.008);
		float hv = h21(floor(p / vec2(0.6, 0.3)));
		col = vec3(0.60, 0.60, 0.62) * (0.94 + 0.07 * hv) * (1.0 - 0.14 * b) * (0.96 + 0.05 * big);
		// 石板上的污渍 / 口香糖斑（平涂的一小块）
		col *= 1.0 - 0.07 * step(0.76, fbm(p * 0.6 + 1.7));
	}
	// 盲道：人行道 / 广场贴着路沿一条黄的（凸点），录像里路口转角一圈都是
	if (cls == 0 || cls == 2) {
		float tw = smoothstep(0.5 - aa - 0.30, 0.5 - aa - 0.27, cov) * (1.0 - smoothstep(0.5 - aa - 0.17, 0.5 - aa - 0.15, cov));
		float dots = step(0.3, length(fract(p / 0.075) - 0.5));
		col = mix(col, vec3(1.0, 0.80, 0.14) * (0.88 + 0.12 * dots), tw);
	}
	// 沥青：细颗粒 + 大块补丁的深浅
	vec3 asph = vec3(0.35, 0.36, 0.39) * (0.95 + 0.06 * big) * (0.985 + 0.03 * vnoise(p * 6.0));
	// 大块补丁 + 零星油渍：硬边的平涂色块（不要渐变）
	asph *= 1.0 - 0.06 * step(0.66, fbm(p * 0.03 + 17.0));
	asph *= 1.0 - 0.18 * step(0.86, fbm(p * 0.9 + 5.0)) * step(0.6, vnoise(p * 0.1));
	asph *= 1.0 - 0.08 * step(0.72, fbm(p * 0.12 + 9.0));
	// 细裂缝：噪声的等值线，画成墨线
	float cr = abs(fbm(p * 0.35 + 3.3) - 0.5);
	asph *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.008 + fwidth(cr), cr)) * step(0.80, vnoise(p * 0.05)) * (1.0 - smoothstep(25.0, 60.0, length(CAMERA_POSITION_WORLD - v_wp)));
	// 路边的黄线（禁停线）：路面里离路沿十几厘米一条
	float yl = smoothstep(0.62, 0.64, cov) * (1.0 - smoothstep(0.71, 0.73, cov));
	float wear = 0.75 + 0.25 * step(0.3, vnoise(p * 2.0));
	asph = mix(asph, vec3(0.98, 0.80, 0.12) * wear, yl);
	col = mix(col, asph, road);
	col = mix(col, vec3(0.84, 0.84, 0.83), curb);
	// 楼脚的一圈暗（离楼 0 ~ 1 米，淡淡的）
	float dbl = g.b * 8.0;
	col *= mix(0.80, 1.0, smoothstep(0.0, 1.0, dbl));
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
