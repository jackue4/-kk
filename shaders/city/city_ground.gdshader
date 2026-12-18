shader_type spatial;
// 涩谷关卡的地面：按烘好的地面图（city_data.gd 的 gmap）分沥青路 / 人行道砖 / 广场石板 / 草地 / 道砟，
// 路沿石按路面覆盖率（4 倍超采样烘的，线性插值后边缘是平滑的）画，楼脚按离楼距离压暗一圈。
render_mode cull_back;
// 12-09 晚起走游戏的两段式三渲二光照（同 city_bldg）：楼的投影是一整块干净的蓝紫，颜色是平涂的，所以细碎的噪声都收小了
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform sampler2D gmap : filter_linear, repeat_disable;
// PF-55n：gmap 现在是 RG8（R = 路面覆盖率，G = 离楼距离；原 RGBA8 的 G、B）。--pf55n-baseline 对照时传原 RGBA8，置 true 读 .gb
uniform bool gmap_rgba = false;
uniform sampler2D gcls : filter_nearest, repeat_disable;
uniform float half_n = 1024.0;
uniform float n_px = 2048.0;
uniform bool srgb_in = true;            // 同 city_bldg：手写颜色是 sRGB，Forward+ 转线性
// 12-09 晚循环世界：世界按 period 米首尾相接（0 = 不循环）。邻格的复制体（city_world._build_mirrors）节点在 ±period 外，
// 按节点位置（每块地面一个常数）折回那一格再查地面图 / 算花纹，接缝两边对得上；离镜头多远还是按真实位置 v_wp 算
uniform float period = 0.0;
// CO-01 清爽路面：1 = 去掉沥青的补丁 / 油渍 / 裂缝和掉漆，沥青偏蓝灰、人行道换成浅色小砖；0 = 原来的旧街
uniform float clean_k = 0.0;
uniform float pave_dim = 0.0;           // 夜里浅色的地砖 / 石板压几成（沥青不压）：大广场不再是一整片亮蓝
uniform float spill = 0.0;              // 夜里店面照到门前地上的暖光（city_mood 按时辰给，12-16）
// CL-01 地面贴图（cl_life 灌）：0 沥青 1 人行道砖 2 广场石板 3 草地 4 沙 5 海边步道；gnd_on = 0 时照旧用程序花纹
uniform sampler2DArray gnd : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float gnd_on = 0.0;
// PF-52b：路面漆（斑马线 stripes + 车道线 dashes，4.6 万条）从道具实例改成在这里画。数据是 city_bake.py 烘的
// road_paint.bin（矢量贴图，见 write_road_paint）：全城按 paint_cell 米切格，paint_idx 每格一个像素 = 「从第几项起（RGB 24 位）、
// 有几项（A）」，paint_data 每项一个 RGBAH 像素 = 一条漆（中心相对格心的 x / z、长轴单位向量 ×（尺寸类型 + 1））。
// 0.15 米的车道线按光栅贴图存要 8 像素/米、几十 MB，矢量存全城才 2.3 MB，近看边缘也是锐的。
// 由 city_props.gd 在道具阶段绑上（paint_on）；旧包 / 对照开关不绑，照旧建实例，这里整段跳过。
uniform bool paint_on = false;
uniform sampler2D paint_idx : filter_nearest, repeat_disable;
uniform sampler2D paint_data : filter_nearest, repeat_disable;
uniform float paint_cell = 4.0;
uniform float paint_span = 960.0;       // 漆的坐标范围 [-span, span)，循环世界 = period / 2
uniform int paint_grid = 480;
uniform int paint_w = 1024;
uniform vec4 paint_sz0;                 // 尺寸类型 (半长, 半宽)：sz0 = 类型 0、1，sz1 = 2、3 ……
uniform vec4 paint_sz1;
uniform vec4 paint_sz2;
uniform vec4 paint_sz3;
uniform float paint_far = 600.0;        // 原 Markings 的可见距离（手机 ×0.7），最后 10% 淡出
// HR 路口沥青细节（_tasks/city_hero/street_kit.py --ground 出图，city_world_scene._hr_ground 从内容包绑）：只在路面像素算，只改深浅，不反光。
// hr_gnd：RGB = 骨料明暗（4 米一张），A = 裂缝 / 灌缝 + 大块深浅（转 30°、12 米一张），0.5 = 不变。
// hr_wear：路口 448 米见方（hr_wear_rect = 左上 x、z、边长），L = 有符号磨损（0.5 不变，> 0.5 轮迹磨亮，< 0.5 车道正中油迹），A = 补过的路面块（距离场，0.5 = 边，0.5 / 米）
uniform sampler2D hr_gnd : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D hr_wear : filter_linear_mipmap, repeat_disable;
uniform float hr_gnd_on = 0.0;
uniform float hr_wear_on = 0.0;
uniform vec3 hr_wear_rect = vec3(-229.0, -226.0, 448.0);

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

// 一维盒式过滤：像素足迹 f 宽的窗口里，[-h, h] 占多少
float paint_box(float x, float h, float f) {
	return clamp((min(x + f * 0.5, h) - max(x - f * 0.5, -h)) / f, 0.0, 1.0);
}
// 本格几条漆的覆盖率取最大；dpx / dpy 是 p 的屏幕导数（在 fragment 开头算，循环里不能求导）
float road_paint(vec2 p, vec2 dpx, vec2 dpy) {
	vec2 q = p + paint_span;
	if (period > 0.0) {
		q = mod(q, period);
	}
	ivec2 cell = clamp(ivec2(floor(q / paint_cell)), ivec2(0), ivec2(paint_grid - 1));
	ivec4 head = ivec4(round(texelFetch(paint_idx, cell, 0) * 255.0));
	int cnt = head.a;
	if (cnt == 0) {
		return 0.0;
	}
	int start = head.r + head.g * 256 + head.b * 65536;
	vec2 rel = q - (vec2(cell) + 0.5) * paint_cell;
	float cov = 0.0;
	for (int k = 0; k < cnt; k++) {
		int e = start + k;
		vec4 m = texelFetch(paint_data, ivec2(e % paint_w, e / paint_w), 0);
		float mlen = length(m.zw);
		int t = int(mlen + 0.5) - 1;
		vec2 u = m.zw / mlen;
		vec2 v = vec2(-u.y, u.x);
		vec4 pair = t < 2 ? paint_sz0 : (t < 4 ? paint_sz1 : (t < 6 ? paint_sz2 : paint_sz3));
		vec2 hs = (t % 2 == 0) ? pair.xy : pair.zw;
		vec2 d = rel - m.xy;
		// 足迹按漆的两条轴分别投影（斜看时沿视线方向更宽），封顶 1 米 = 烘焙时格外多收的 0.5 米 × 2
		float fu = clamp(abs(dot(dpx, u)) + abs(dot(dpy, u)), 0.002, 1.0);
		float fv = clamp(abs(dot(dpx, v)) + abs(dot(dpy, v)), 0.002, 1.0);
		cov = max(cov, paint_box(dot(d, u), hs.x, fu) * paint_box(dot(d, v), hs.y, fv));
		if (cov >= 1.0) {
			break;
		}
	}
	return cov;
}

void fragment() {
	vec2 uv = (v_wp.xz + v_off + half_n) / n_px;
	vec4 g4 = texture(gmap, uv);
	vec2 g = gmap_rgba ? g4.gb : g4.rg;   // x = 路面覆盖率，y = 离楼距离
	int cls = int(texture(gcls, uv).r * 255.0 + 0.5);
	vec2 p = v_wp.xz + v_off;
	// 路面漆的盒式过滤要用 p 的导数；放在所有分支之前求，保证在一致控制流里
	vec2 p_dx = dFdx(p);
	vec2 p_dy = dFdy(p);
	float cov = g.x;
	float aa = fwidth(cov) * 1.2 + 0.002;
	float road = smoothstep(0.5 - aa, 0.5 + aa, cov);
	// 路沿石：覆盖率 0.5 往外一小段
	float curb = smoothstep(0.5 - aa - 0.16, 0.5 - 0.10, cov) * (1.0 - smoothstep(0.5 - aa, 0.5, cov));
	float big = fbm(p * 0.045);
	vec3 col;
	float rough = 0.9;
	if (gnd_on > 0.5 && cls != 4 && cls != 5) {
		float lay = cls == 3 ? 3.0 : (cls == 2 ? 1.0 : 2.0);
		float k = cls == 3 ? 0.2 : (cls == 2 ? 1.0 / 2.4 : 1.0 / 4.8);
		col = textureGrad(gnd, vec3(p * k, lay), p_dx * k, p_dy * k).rgb;
		// 大块的深浅，远看不显得一格一格重复
		col *= cls == 3 ? mix(vec3(0.90, 0.96, 0.92), vec3(1.05, 1.02, 0.98), smoothstep(0.42, 0.58, big)) : vec3(0.95 + 0.08 * big);
	} else if (cls == 3) {
		col = mix(vec3(0.42, 0.62, 0.26), vec3(0.50, 0.68, 0.30), step(0.55, fbm(p * 0.3))) * (0.95 + 0.06 * vnoise(p * 3.0));
		rough = 1.0;
	} else if (cls == 4) {
		col = mix(vec3(0.52, 0.49, 0.46) * (0.88 + 0.16 * step(0.5, vnoise(p * 4.0))), vec3(0.80, 0.79, 0.79) * (0.975 + 0.025 * step(0.5, vnoise(p * 9.0))), clean_k);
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
		red = mix(red, vec3(0.80, 0.71, 0.66), clean_k);
		brown = mix(brown, vec3(0.86, 0.78, 0.71), clean_k);
		grey = mix(grey, vec3(0.76, 0.77, 0.79), clean_k);
		col = mix(red, brown, step(0.72, hv));
		col = mix(col, grey, step(0.94, hv) + step(0.80, fbm(p * 0.05 + 4.0)) * 0.5);
		col *= 0.94 + 0.07 * h21(cell + 7.0);
		col *= 1.0 - 0.14 * b;
		col *= 0.96 + 0.05 * big;
	} else {
		// 广场 / 步行街：灰石板（八公口那片），石缝明显
		float b = bricks(p, vec2(0.6, 0.3), 0.008);
		float hv = h21(floor(p / vec2(0.6, 0.3)));
		col = mix(vec3(0.60, 0.60, 0.62), vec3(0.75, 0.76, 0.78), clean_k) * (0.94 + 0.07 * hv) * (1.0 - 0.14 * b) * (0.96 + 0.05 * big);
		// 石板上的污渍 / 口香糖斑（平涂的一小块）
		col *= 1.0 - 0.07 * (1.0 - clean_k) * step(0.76, fbm(p * 0.6 + 1.7));
	}
	// 盲道：人行道 / 广场贴着路沿一条黄的（凸点），录像里路口转角一圈都是
	if (cls == 0 || cls == 2) {
		float tw = smoothstep(0.5 - aa - 0.30, 0.5 - aa - 0.27, cov) * (1.0 - smoothstep(0.5 - aa - 0.17, 0.5 - aa - 0.15, cov));
		float dots = step(0.3, length(fract(p / 0.075) - 0.5));
		col = mix(col, vec3(1.0, 0.80, 0.14) * (0.88 + 0.12 * dots), tw);
	}
	// 沥青：细颗粒 + 大块补丁的深浅
	float old_k = 1.0 - clean_k;
	vec2 wuv = (p - hr_wear_rect.xy) / hr_wear_rect.z;
	bool w_in = hr_wear_on > 0.5 && all(greaterThan(wuv, vec2(0.0))) && all(lessThan(wuv, vec2(1.0)));
	vec3 asph = mix(vec3(0.35, 0.36, 0.39), vec3(0.44, 0.47, 0.52), clean_k) * (0.95 + 0.06 * big) * (0.985 + 0.03 * vnoise(p * 6.0));
	if (gnd_on > 0.5) {
		// HR 细节开着时沥青底色只取这层的平均色（最小一级缩略），花纹交给 hr_gnd：这层 4 米一张的色斑远看一格一格重复
		asph = (hr_gnd_on > 0.5 ? textureLod(gnd, vec3(0.5, 0.5, 0.0), 12.0).rgb : textureGrad(gnd, vec3(p * 0.25, 0.0), p_dx * 0.25, p_dy * 0.25).rgb) * (0.95 + 0.08 * big);
		// 修补过的路面（车辙图外面才用；里面按 hr_wear 的补丁）：偶尔一块比周围浅一点、偏暖，边上一道深色灌缝线——不压暗，免得像影子
		if (!w_in) {
			vec2 pc = floor(p / vec2(7.0, 4.6));
			vec2 pf = abs(fract(p / vec2(7.0, 4.6)) - 0.5) * vec2(7.0, 4.6);
			vec2 ph = vec2(0.8, 0.6) + vec2(1.9, 1.2) * vec2(h21(pc + 3.0), h21(pc + 5.0));
			float pdd = max(pf.x - ph.x, pf.y - ph.y);
			float pfw = fwidth(p.x) + 0.01;
			float pon = step(0.90, h21(pc));
			asph = mix(asph, asph * vec3(1.09, 1.07, 1.03), pon * (1.0 - smoothstep(-pfw, pfw, pdd)));
			asph *= 1.0 - 0.38 * pon * (1.0 - smoothstep(0.02, 0.02 + pfw, abs(pdd))) * clamp(0.05 / pfw, 0.0, 1.0);
		}
		// 靠路沿一条浅色的混凝土排水边沟（约 0.4 米），和沥青交界一道细缝
		float gut = 1.0 - smoothstep(0.78 - aa, 0.78 + aa, cov);
		asph = mix(asph, vec3(0.72, 0.73, 0.75) * (0.97 + 0.05 * vnoise(p * 5.0)), gut);
		asph *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, aa * 1.5 + 0.01, abs(cov - 0.785)));
	}
	// HR：路面骨料 / 裂缝 / 中块斑驳 / 车辙 / 油迹 / 补丁（只在路面像素取样：普通档 2 次，车辙图范围里 3 次；第三轮）
	if (hr_gnd_on > 0.5 && road > 0.001) {
		float agg = textureGrad(hr_gnd, p * 0.25, p_dx * 0.25, p_dy * 0.25).r;
		mat2 rot = mat2(vec2(0.866, 0.5), vec2(-0.5, 0.866)) * (1.0 / 12.0);
		float crk = textureGrad(hr_gnd, rot * p, rot * p_dx, rot * p_dy).a;
		// 裂缝 / 灌缝（A 低于 0.5 的细线）按 30 米级的噪声只留四成地方，长路上不显 12 米一个重复
		float crk_d = crk - 0.5;
		crk_d *= crk_d < 0.0 ? smoothstep(0.50, 0.62, vnoise(p * 0.035 + 11.0)) : 1.0;
		float wl = 0.0;
		float pm = 0.0;
		float seam = 0.0;
		if (w_in) {
			// 斜看时按短轴取缩略级（相当于各向异性的短轴）：长轴方向缩略会把补丁的直边糊成一团波浪
			vec2 wg = (dot(p_dx, p_dx) < dot(p_dy, p_dy) ? p_dx : p_dy) / hr_wear_rect.z;
			vec4 w = textureGrad(hr_wear, wuv, wg, wg);
			float fw = fwidth(w.a) + 0.004;        // A 是距离场（0.5 / 米）
			pm = smoothstep(0.5 - fw, 0.5 + fw, w.a);
			wl = (w.r - 0.5) * (1.0 - 0.8 * pm);  // 补过的块是新铺的：轮迹 / 油迹淡很多
			// 灌缝线约 4 厘米宽；远了线变细就按宽度淡掉，不糊成一圈暗边
			seam = (1.0 - smoothstep(0.0, 0.012 + fw, abs(w.a - 0.5))) * clamp(0.03 / (0.012 + fw), 0.0, 1.0) * (1.0 - smoothstep(0.03, 0.10, fw));
		}
		float lw = max(wl, 0.0) * 2.0;             // 轮迹 0~0.45
		float oil = max(-wl, 0.0) * 2.0;           // 油迹 0~0.75
		// 骨料：补丁和轮迹上磨得平一点（颗粒对比小）
		float ak = 0.46 * (1.0 - 0.45 * pm) * (1.0 - 0.5 * lw);
		asph *= (1.0 - 0.5 * ak + ak * agg) * (1.0 + 0.32 * crk_d * (1.0 - pm));
		// 中块斑驳（1~3 米）+ 很大块的深浅（百米级）：中远处不再是一整片平灰
		asph *= 0.94 + 0.12 * (vnoise(p * 0.9 + 23.0) * 0.6 + vnoise(p * 0.37 + 7.0) * 0.4);
		asph *= 0.95 + 0.10 * vnoise(p * 0.011 + 41.0);
		// 轮迹浅、车道正中油迹深（中性偏暖的暗，不是影子那种蓝紫）
		asph *= 1.0 + 0.48 * lw;
		asph *= mix(vec3(1.0), vec3(0.64, 0.63, 0.62), min(oil * 1.2, 1.0));
		// 补丁：旧补的块略浅略暖、颗粒细，边上一道深色灌缝线
		asph = mix(asph, asph * vec3(1.10, 1.08, 1.04), pm);
		asph *= 1.0 - 0.45 * seam;
	}
	// 大块补丁 + 零星油渍：硬边的平涂色块（不要渐变）
	asph *= 1.0 - 0.06 * old_k * step(0.66, fbm(p * 0.03 + 17.0));
	asph *= 1.0 - 0.18 * old_k * step(0.86, fbm(p * 0.9 + 5.0)) * step(0.6, vnoise(p * 0.1));
	asph *= 1.0 - 0.08 * old_k * step(0.72, fbm(p * 0.12 + 9.0));
	// 细裂缝：噪声的等值线，画成墨线
	float cr = abs(fbm(p * 0.35 + 3.3) - 0.5);
	asph *= 1.0 - 0.22 * old_k * (1.0 - smoothstep(0.0, 0.008 + fwidth(cr), cr)) * step(0.80, vnoise(p * 0.05)) * (1.0 - smoothstep(25.0, 60.0, length(CAMERA_POSITION_WORLD - v_wp)));
	// 路边的黄线（禁停线）：路面里离路沿十几厘米一条
	float yl = gnd_on > 0.5 ? smoothstep(0.82, 0.84, cov) * (1.0 - smoothstep(0.91, 0.93, cov)) : smoothstep(0.62, 0.64, cov) * (1.0 - smoothstep(0.71, 0.73, cov));      // 有排水边沟时画在边沟外
	float wear = mix(0.75, 1.0, clean_k) + 0.25 * old_k * step(0.3, vnoise(p * 2.0));
	asph = mix(asph, vec3(0.98, 0.80, 0.12) * wear, yl);
	col = mix(col, asph, road);
	col = mix(col, vec3(0.84, 0.84, 0.83), curb);
	// 楼脚的一圈暗（离楼 0 ~ 1 米，淡淡的）
	float dbl = g.y * 8.0;
	col *= mix(0.80, 1.0, smoothstep(0.0, 1.0, dbl));
	// 路面漆：原来是贴地的独立面片，不吃楼脚压暗，所以放在压暗之后；颜色 / 磨损斑沿用原 PAINT_SHADER（city_props.gd）
	if (paint_on) {
		float pdist = length(CAMERA_POSITION_WORLD - v_wp);
		if (pdist < paint_far) {
			float pc = road_paint(p, p_dx, p_dy) * (1.0 - smoothstep(paint_far * 0.9, paint_far, pdist));
			if (pc > 0.0) {
				float w = vnoise(p * 1.3) * 0.6 + vnoise(p * 5.1 + 3.0) * 0.4;
				vec3 pcol = vec3(0.95, 0.95, 0.94);
				pcol = mix(pcol, vec3(0.78, 0.78, 0.80), step(0.72, w) * 0.6 * old_k);
				if (clean_k < 0.5 && vnoise(p * 7.0) > 0.9) {
					pcol = mix(pcol, vec3(0.42, 0.43, 0.46), 0.4);
				}
				col = mix(col, pcol, pc);
			}
		}
	}
	col *= 1.0 - pave_dim * (1.0 - road);
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	if (spill > 0.001) {
		// 离楼越近越亮，七米外没有；一段亮一段暗（不是家家都开着门）
		float near_b = clamp(1.0 - dbl / 7.0, 0.0, 1.0);
		float open_k = smoothstep(0.30, 0.62, vnoise(p * 0.11 + 5.0));
		EMISSION = ALBEDO * vec3(1.0, 0.62, 0.30) * near_b * near_b * open_k * spill;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
