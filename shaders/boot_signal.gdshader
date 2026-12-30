shader_type canvas_item;
// 由 _tasks/boot_intro/build.py 从 signal.glsl 生成，别直接改。网页用的是同一份。
#define TEX(s, uv) textureLod(s, uv, 0.0)
#define GAME(uv) textureLod(t_game, uv, 0.0).rgb
uniform sampler2D t_game : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D t_mark : filter_linear, repeat_disable;
uniform sampler2D t_morning : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_noon : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_evening : filter_linear_mipmap, repeat_disable;
uniform sampler2D t_guide : filter_linear, repeat_disable;
uniform sampler2D t_hero : filter_linear, repeat_disable;
uniform sampler2D t_cards : filter_linear, repeat_disable;
uniform float clock;
uniform float loopt;
uniform float show;
uniform float idle;
uniform float cut;
uniform float lost;
uniform float leave;
uniform float calm;
uniform float wide;
uniform float grain;
uniform float fit;
uniform vec3 cam_x;
uniform vec3 cam_y;
uniform vec3 cam_z;
uniform vec2 res = vec2(1600.0, 900.0);

// 涩谷大屏 · 启动演出的画面。网页（WebGL）和 Windows（canvas_item）共用这一份，build.py 只在两头各加几行声明。
// 只用两边都认的写法：小数写全、不用数组。预处理只有 #ifdef：网页把它编成两个程序，INTRO 只有整屏开场、ROOM 只有涩谷，
// 先编小的那个，画面能早一两秒出来；Windows 整个编一次，多一个 GAME（读到底下的游戏画面）。y 朝下，和贴图一致。
//
// 开场其实是放在一块楼面大屏上的：放完镜头往后退，退出涩谷站前大楼的屏幕，看到整个路口（实机航拍，早、午、晚轮着来）；
// 载入期间镜头慢慢往大屏靠，载完一头扎进去，屏幕里已经是游戏。
//
// 时钟：clock = 开场秒数（到 AIR 为止是整屏开场，之后镜头拉远）；loopt = 循环秒数 [0,LOOP)；idle = 停在出品卡上等引擎时走的秒数；
//       show = 大屏节目放到第几秒 [0,LOOP)，平时就是 loopt，要停台时宿主把它按住；cut = 换台雪花 0..1；
//       leave = 离场 0..1；res = 像素；calm = 1 时没有抖动、换台和推拉；lost = 1 时大屏没信号（载入失败）。
// 镜头：cam_x / cam_y / cam_z = 屏幕 → 大屏平面的单应矩阵三行，grain = 平面上一屏高有多长，wide = 1 拉远、0 贴着屏幕，
//       fit = 游戏画面在大屏上的倍数。都由宿主算（painter.js 的 bootCam、boot_screen.gd 的 _camera，同一套算式）。
//
//  0.25 开机扫描线   0.75 miniwan   4.05 失去同步   4.45 换台 5 下   6.00 校徽锁定   6.60 字标   7.30 铺底   8.00 镜头拉远
//
// 两边宿主也要用的时刻。build.py 把它们填进网页，--check 时核对 boot_screen.gd 里的同名常量：
//@ AIR=8.0 HOME=11.0 LOOP=32.0 LEAVE=2.0 SKIP_FROM=3.0 CARD=3.9 HOLD=7.92 BAR=9.1 NOTICE_AT=0.86 NOTICE_LEN=3.35 ASPECT=2.41282
// 大屏平面 → 底图的单应矩阵（bake.py city 打印的），宿主和下面的 city() 都用。代码里 %名字% 的地方都由 build.py 照这两行填，数只写这一处：
//# 0.114040 0.026011 0.603105 0.011561 0.081000 0.430541 0.044063 0.021596 1.0

const float AIR = 8.00;
const float LOOP = 32.00;
const float TAU2 = 6.2831853;
const float ASPECT = 2.41282;                  // 底图宽高比
const vec2 LED = vec2(1.8, 1.0);                // 大屏半幅。平面坐标：屏心为原点，竖 ±1
const vec4 LED_A = vec4(1.538, 2.411, 1.099, 0.616);       // 同一面墙上的两块小屏：中心、半幅
const vec4 LED_B = vec4(-1.474, 3.349, 1.096, 0.616);
// 小屏的节目比大屏错开多少秒。别用 4 的倍数（三块屏会同一下换台）；引擎启动时大屏停在 1.0 到 3.3 秒，加上这个数也要避开换台那一下
const float LATE_A = 11.4;
const float LATE_B = 20.4;
const vec3 COBALT = vec3(0.184, 0.420, 1.0);
const vec3 AMBER = vec3(1.0, 0.690, 0.180);
const vec3 INK = vec3(0.022, 0.036, 0.088);
const vec3 PAPER = vec3(0.955, 0.975, 1.0);
const float SDF = 0.046875;                     // 2 * RANGE / 1024

float hash1(vec2 p) {
	vec3 q = fract(vec3(p.x, p.y, p.x) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float ramp(float a, float b, float x) { return clamp((x - a) / (b - a), 0.0, 1.0); }
float ease(float a, float b, float x) { float k = ramp(a, b, x); return k * k * (3.0 - 2.0 * k); }
float outc(float x) { float k = 1.0 - clamp(x, 0.0, 1.0); return 1.0 - k * k * k; }
float over(float x) { float k = clamp(x, 0.0, 1.0) - 1.0; return 1.0 + 2.9 * k * k * k + 1.9 * k * k; }
float fill(float d, float px) { return clamp(d / px + 0.5, 0.0, 1.0); }
float inside(vec2 p, vec2 h) { return step(abs(p.x), h.x) * step(abs(p.y), h.y); }

// ---- 图集。返回到边的距离（正 = 里面），单位 = 传进来的坐标
vec3 atlas(vec2 uv) { return (TEX(t_mark, uv).rgb - 0.5) * SDF; }

vec3 mini(vec2 p) {     // 宽 1，高 0.281
	if (inside(p, vec2(0.499, 0.139)) < 0.5) { return vec3(-0.05); }
	return atlas(vec2(p.x + 0.5, p.y + 0.140625));
}

vec3 word(vec2 p) {
	if (inside(p, vec2(0.499, 0.139)) < 0.5) { return vec3(-0.05); }
	return atlas(vec2(p.x + 0.5, p.y + 0.421875));
}

vec3 crest(vec2 p) {    // 边长 1：帽子、左页、右页
	if (inside(p, vec2(0.497)) < 0.5) { return vec3(-0.05); }
	return atlas(vec2((p.x + 0.5) * 0.4375, 0.5625 + (p.y + 0.5) * 0.4375)) * 2.2857;
}

vec2 heart(vec2 p) {    // 闪电、外轮廓
	if (inside(p, vec2(0.497)) < 0.5) { return vec2(-0.05); }
	return atlas(vec2(0.4375 + (p.x + 0.5) * 0.4375, 0.5625 + (p.y + 0.5) * 0.4375)).rg * 2.2857;
}

vec2 bump(float t, float at, float high) {      // 跳一下：at 起跳，0.34 秒落地
	float k = ramp(at, at + 0.34, t);
	return vec2(0.0, high * 4.0 * k * (1.0 - k));
}

float solid(vec2 p) { vec3 c = crest(p); return max(c.x, max(c.y, c.z)); }

// 带厚度的校徽：c 上叠一层。depth 是往左下拉的厚度，open 是三块散开的程度（0 = 合拢）
vec3 badge(vec3 c, vec2 p, float px, vec2 depth, float open, vec3 side, float glow) {
	float hull = -1.0;
	for (int i = 1; i <= 7; i++) { hull = max(hull, heart(p - depth * float(i) / 7.0).y); }
	c = mix(c, side, fill(hull + 0.012 * step(open, 0.02), px));
	float cap = crest(p + vec2(0.0, open * 0.9)).x;
	float lp = crest(p + vec2(open * 0.8, -open * 0.25)).y;
	float rp = crest(p + vec2(-open * 0.8, -open * 0.25)).z;
	vec2 h = heart(p);
	c = mix(c, INK, fill(h.y + 0.012, px) * step(open, 0.02));
	c = mix(c, PAPER, fill(max(cap, max(lp, rp)), px));
	c = mix(c, AMBER, fill(h.x, px) * glow);
	return c;
}

// 字标：四个字一个接一个对上，没对上的时候按块乱跳。对上以后长出和校徽一样的墨边和厚度（厚度减半）
vec3 title(vec3 c, vec2 p, float px, float t, vec3 side, float hop) {
	float n = floor((p.x + 0.5) * 4.0);
	float k = ramp(0.0, 0.34, t - n * 0.13);
	float jam = (1.0 - k) * (1.0 - calm);
	vec2 cell = floor(p * vec2(34.0, 46.0));
	p += (vec2(hash1(cell + floor(t * 26.0)), hash1(cell.yx + 7.0 + floor(t * 26.0))) - 0.5) * vec2(0.13, 0.05) * jam;
	p += bump(hop, n * 0.09, 0.016);
	vec3 d = word(p);
	float on = step(0.001, k) * step(hash1(cell + n), k * 1.5);
	float grown = outc(ramp(0.34, 0.62, t - n * 0.13));
	if (grown > 0.0) {
		vec2 depth = vec2(-0.0133, 0.0165) * grown;
		float hull = d.x;
		for (int i = 1; i <= 4; i++) { hull = max(hull, word(p - depth * float(i) / 4.0).x); }
		c = mix(c, side, fill(hull + 0.0064, px));
		c = mix(c, INK, fill(d.x + 0.0064, px));
	}
	c = mix(c, PAPER, fill(d.x, px) * on);
	return mix(c, AMBER, fill(d.y, px) * step(0.999, k));
}

float wire(float d, float gap, float w, float px) {     // 等距轮廓线
	float f = abs(fract(d / gap + 0.5) - 0.5) * gap;
	return clamp((w - f) / px + 0.5, 0.0, 1.0) * step(d, 0.0) * step(-0.0495, d);
}

float snow(vec2 u, float t) { return hash1(floor(u * vec2(150.0, 190.0)) + floor(t * 24.0) * vec2(17.0, 31.0)); }

vec3 lockup(vec3 bg, vec2 u, float px, float t, vec3 side, float hop) {    // t = 从校徽锁定起算；hop = 从跳那一下起算
	float drop = outc(ramp(0.0, 0.30, t));
	float open = 0.42 * (1.0 - drop);
	vec2 e = (u - vec2(0.0, -0.235)) / 0.86;
	// 落定那一下，从校徽轮廓上弹出去一圈线
	float out1 = ramp(0.24, 0.78, t);
	if (out1 > 0.0 && out1 < 1.0) {
		float k = 1.0 + 0.95 * outc(out1);
		bg = mix(bg, vec3(0.45, 0.75, 1.0), fill(0.0065 * (1.0 - out1) - abs(heart(e / k).y) * k, px / 0.86) * (1.0 - out1));
	}
	vec2 depth = vec2(-0.050, 0.062) * mix(5.0, 1.0, over(ramp(0.05, 0.62, t)));
	vec3 c = badge(bg, e + bump(hop, 0.0, 0.085), px / 0.86, depth, open, side, ease(0.26, 0.34, t));
	return title(c, (u - vec2(0.0, 0.485)) / 1.62, px / 1.62, t - 0.6, side, hop - 0.22);
}

// ---- 开场（整屏）。a：竖向 ±1
vec3 opening(vec2 a, float px, float asp) {
	float t = clock;
	float live = 1.0 - calm;
	vec3 c = INK * 0.42;
	float tick = floor((t + idle) * 24.0);
	if (t < 4.45) {
		float sink = ramp(4.05, 4.45, t) * live;
		a.y = mod(a.y + sink * sink * 3.2 + 1.0, 2.0) - 1.0;                       // 失去垂直同步，往上滚
		float jam = (1.0 - ease(0.75, 1.45, t)) * live + sink;
		float band = floor(a.y * 26.0);
		a.x += (hash1(vec2(band, tick)) - 0.5) * jam * jam * 0.62;
		float wd = min(1.36, asp * 1.62);
		vec2 p = (a - vec2(0.0, -0.13)) / wd;
		float q = px / wd;
		float wipe = ramp(0.75, 1.30, t) * 1.35;
		float seen = step(p.x + 0.5 + hash1(vec2(band, 3.0)) * 0.3, wipe);
		// 两个点：方块蹦两下落定，星星转出来
		float hop = ramp(1.22, 1.78, t);
		float jump = abs(sin(hop * 6.2831853)) * (1.0 - hop) * 0.085 + (1.0 - ramp(1.12, 1.24, t)) * 0.16;
		float beat = idle > 0.0 ? fract(idle / 1.7) * 1.7 : max(t - 2.35, 0.0);      // 停住以前自己先来一次，停多久就接着来几次
		jump += bump(beat, 0.55, 0.030).y * live;
		vec3 d = mini(p);
		float cube = mini(p + vec2(0.0, jump)).y;
		float pop = max(0.02, over(ramp(1.62, 1.95, t)));
		vec2 star = vec2(-0.0205, -0.0893);
		float turn = (1.0 - ramp(1.62, 2.0, t)) * 1.6 + 1.5707963 * ease(1.05, 1.45, beat) * live;
		vec2 r = p - star;
		r = vec2(r.x * cos(turn) - r.y * sin(turn), r.x * sin(turn) + r.y * cos(turn)) / pop;
		float spark = max(abs(r.x), abs(r.y)) < 0.055 ? mini(star + r).z * pop : -0.05;
		c = mix(c, PAPER, fill(d.x, q) * seen);
		c = mix(c, PAPER, fill(cube, q) * step(1.12, t));
		c = mix(c, AMBER, fill(spark, q) * step(1.62, t));
		c += COBALT * 0.10 * snow(a, t) * (jam * 0.8 + 0.12 * live);
		return c * (1.0 - 0.75 * sink) * (1.0 - calm * ramp(4.0, 4.4, t));
	}
	if (t < 6.0) {
		// 换台：长短不一的五个画面，换的是颜色和形状，不闪白。每切一下先错一格、撕几条。
		// 白色大块只在前三个里有，后两个的主体压到和底色差不到一成亮度：不然滚几下、撕几下，半个画面一秒要闪四五次（measure.cjs flash 量的）
		float k = t - 4.45;
		float n = 0.0;
		float f = k / 0.40;
		float since = k;
		if (k >= 1.25) { n = 4.0; since = k - 1.25; f = since / 0.30; }
		else if (k >= 0.98) { n = 3.0; since = k - 0.98; f = since / 0.27; }
		else if (k >= 0.64) { n = 2.0; since = k - 0.64; f = since / 0.34; }
		else if (k >= 0.40) { n = 1.0; since = k - 0.40; f = since / 0.24; }
		float seed = floor(t * 18.0);
		float slam = (1.0 - ramp(0.0, 0.075, since)) * live;
		a.y = mod(a.y + slam * 0.14 + 1.0, 2.0) - 1.0;
		a.x += (hash1(vec2(floor(a.y * 22.0), seed)) - 0.5) * live * (0.06 * step(0.80, hash1(vec2(seed, floor(a.y * 5.0)))) + 0.30 * slam);
		float grad = a.y * 0.5 + 0.5;
		vec2 b = a / min(1.0, asp / 1.12);       // 竖屏按宽度缩，主体别出画
		float bp = px / min(1.0, asp / 1.12);
		if (n < 0.5) {          // 闪电特写，一路推近
			c = mix(vec3(0.05, 0.16, 0.62), vec3(0.03, 0.42, 0.72), grad);
			float z = 3.3 + 1.1 * f * f;
			vec2 p = a / z + vec2(-0.02, 0.16);
			float d = heart(p).x;
			c = mix(c, vec3(0.45, 0.75, 1.0), 0.60 * wire(d + t * 0.012, 0.011, 0.0011, px / z) * step(d, -0.004));
			return mix(c, AMBER, fill(d, px / z));
		}
		if (n < 1.5) {          // 校徽转过身来，拖着横影
			float s = mix(0.16, 0.92, f * f * (3.0 - 2.0 * f));
			vec2 p = b / 1.75;
			c = mix(vec3(0.075, 0.270, 0.900), vec3(0.030, 0.430, 0.860), step(0.0, a.y + 0.22 * a.x));
			float lag = 0.05 + (1.0 - f) * 0.34 * hash1(vec2(floor(a.y * 70.0), seed));
			c = mix(c, vec3(0.030, 0.090, 0.400), fill(solid(vec2((p.x + lag) / s, p.y - 0.03)) * s, bp / 1.75));
			return mix(c, PAPER, fill(solid(vec2(p.x / s, p.y)) * s, bp / 1.75));
		}
		if (n < 2.5) {          // 学位帽一顶接一顶往上飞。底是四条硬色带
			float y = a.y + 0.16 * a.x + 0.10 * f;
			c = vec3(0.040, 0.100, 0.420);
			c = mix(c, vec3(0.090, 0.290, 0.880), step(-0.42, y));
			c = mix(c, vec3(0.240, 0.590, 0.960), step(0.24, y));
			c = mix(c, AMBER * 0.94, step(0.70, y));
			for (int i = 0; i < 4; i++) {
				vec2 p = (b - vec2(0.0, float(i) * 0.52 - 0.45 - f * 0.42 + (1.0 - outc(f * 2.2)) * (0.10 + float(i) * 0.08))) / 1.5;
				float d = crest(p + vec2(0.0, -0.22)).x;
				c = mix(c, vec3(0.030, 0.070, 0.240), fill(d + 0.018, bp / 1.5));
				c = mix(c, mix(PAPER, vec3(0.42, 0.66, 1.0), float(i) * 0.26), fill(d, bp / 1.5));
			}
			return c;
		}
		if (n < 3.5) {          // 字标穿过画面，轮廓线一圈圈
			vec2 p = (a - vec2(2.5 - f * 2.3, 0.0)) / 7.6;
			float d = word(p).x;
			c = mix(vec3(0.050, 0.150, 0.600), vec3(0.020, 0.070, 0.360), grad);
			c = mix(c, vec3(0.24, 0.48, 0.95), wire(d, 0.0060, 0.0008, px / 7.6) * step(-0.0215, d));
			return mix(c, vec3(0.110, 0.310, 0.880), fill(d, px / 7.6));
		}
		// 信号最烂的一下：校徽的一角，对不齐、往上滚、越撕越碎，看不全
		a.y = mod(a.y + f * 1.3 * live + 1.0, 2.0) - 1.0;
		a.x += (hash1(vec2(floor(a.y * 13.0), seed + 3.0)) - 0.5) * (0.12 + 0.75 * f * f) * live;
		vec2 p = a / 4.4 + vec2(0.17, -0.10);
		float o = (0.010 + 0.022 * f) * live;
		c = vec3(0.060, 0.120, 0.340) * (0.45 + 1.2 * snow(a, t));
		float lf = fill(solid(p + vec2(o, 0.0)), px / 4.4);
		float rt = fill(solid(p - vec2(o, 0.0)), px / 4.4);
		c = mix(c, AMBER, lf * (1.0 - rt));
		c = mix(c, COBALT, rt * (1.0 - lf));
		return mix(c, vec3(0.130, 0.300, 0.760), lf * rt);
	}
	return c;
}

vec3 plate(float n) {       // 每个节目的底色：台标 / 跑步 / 课表 / 剑 / 天气 / 飞行 / 失物 / 拳
	if (n < 0.5) { return vec3(0.128, 0.330, 0.905); }
	if (n < 1.5) { return vec3(0.260, 0.600, 0.950); }
	if (n < 2.5) { return vec3(0.075, 0.205, 0.640); }
	if (n < 3.5) { return vec3(0.060, 0.150, 0.560); }
	if (n < 4.5) { return vec3(0.070, 0.340, 0.760); }
	if (n < 5.5) { return vec3(0.180, 0.520, 0.930); }
	if (n < 6.5) { return vec3(0.075, 0.180, 0.580); }
	return vec3(0.110, 0.290, 0.820);
}

#ifndef ROOM
vec3 intro(vec2 a, float ap, float asp) {
	vec3 c = opening(a, ap, asp);
	if (clock >= 6.0) {
		float asq = min(1.0, asp / 1.12);
		float t = clock - 6.0;
		// 底色顺着校徽的轮廓往外铺满，前面走一圈琥珀线。放到多大由画面最远的角定
		vec2 e = (a / asq - vec2(0.0, -0.235)) / 0.86;
		float big = length(vec2(asp / asq, 1.0 / asq + 0.235)) / 0.86 / 0.27;
		float grow = ramp(1.30, 1.86, t);
		float wide1 = 0.90 * pow(big / 0.90, grow * grow * (1.6 - 0.6 * grow));
		float inner = max(step(-0.036, heart(e / wide1).y) * step(1.30, t), max(step(1.86, t), calm));
		float rim = step(-0.036, heart(e / (wide1 * 1.07)).y) * step(1.30, t) * (1.0 - inner);
		vec3 bg = INK * 0.42 + vec3(0.02, 0.03, 0.06) * snow(a, clock) * (1.0 - ramp(0.1, 0.9, t)) * (1.0 - calm);
		bg = mix(mix(bg, AMBER, rim), plate(0.0), inner);
		float kick = (1.0 - ramp(0.0, 0.25, t)) * (1.0 - calm);
		a.x += (hash1(vec2(floor(a.y * 24.0), floor(clock * 24.0))) - 0.5) * kick * 0.25;
		c = lockup(bg, a / asq, ap / asq, mix(t, 9.0, calm), mix(COBALT * 0.62, vec3(0.040, 0.100, 0.330), inner), idle > 0.0 ? fract(idle / 1.7) * 1.7 - 0.5 : -1.0);      // 停在这里等引擎时，隔一会蹦一下
		c *= mix(1.0, ramp(0.0, 0.45, t), calm);
	}
	// 开机：一道亮线先横着拉开，再竖着打开
	if (clock < 0.8) {
		float hx = outc(ramp(0.22, 0.42, clock)) * 1.3;
		float hy = 0.004 + outc(ramp(0.42, 0.75, clock));
		float lit = step(abs(a.x), hx * asp) * step(abs(a.y), hy) * step(0.22, clock);
		float hot = 1.0 - ramp(0.40, 0.72, clock);
		c = mix(vec3(0.0), mix(c, vec3(0.62, 0.80, 1.0), hot * smoothstep(hy, hy * 0.2, abs(a.y))), lit);
	}
	return c;
}
#endif

#ifndef INTRO
// ---- 大屏里的节目。u：屏内坐标，竖 ±1、横 ±1.8
vec3 cardpix(vec2 p, float n) { return TEX(t_cards, vec2(p.x / 640.0, (clamp(p.y, 1.5, 354.5) + (n - 1.0) * 356.0) / 1068.0)).rgb; }

float within(vec2 p, vec4 b) { return step(b.x, p.x) * step(p.x, b.z) * step(b.y, p.y) * step(p.y, b.w); }

// 图文节目：1 课表、2 天气、3 失物招领。p 是卡片像素（640×356）。写完以后每样东西按两格动画动起来
vec3 cardpic(vec2 u, float n, float t, vec3 bg) {
	// 底纹：同一个校徽放得很大，轮廓一圈圈往外走，每 4 秒正好走整数格
	float ring = heart(u * 0.200 + vec2(-0.13, 0.06)).y;
	bg *= 1.0 + 0.16 * step(0.5, fract(ring / 0.0165 + t * 0.5)) * step(-0.049, ring);
	vec2 p = (u / LED * 0.5 + 0.5) * vec2(640.0, 356.0);
	float live = 1.0 - calm;
	float pose = step(0.5, fract(t * 1.5)) * live;
	vec2 o = vec2(0.0);
	vec4 box = vec4(0.0, 0.0, 640.0, 356.0);
	float ghost = 0.0;
	if (n < 1.5) {
		if (p.y > 112.0 && p.y < 262.0) {
			if (p.x < 222.0) { box = vec4(60.0, 126.0, 190.0, 248.0); o.y = -11.0 * pose * step(0.75, t); }                   // 鞋一蹦一蹦
			else if (p.x < 417.0) { box = vec4(255.0, 126.0, 385.0, 248.0); ghost = step(1.4, t) * step(0.60, fract(t * 1.1)) * live; o.x = 19.0 * ghost; }    // 人闪开，原地留个影
			else { box = vec4(448.0, 120.0, 584.0, 252.0); o.x = (step(0.5, fract(t * 11.0)) * 8.0 - 4.0) * step(1.9, t) * step(0.45, fract(t * 1.1)) * live; }  // 闹钟响
		}
	} else if (n < 2.5) {       // 太阳的光芒一伸一缩
		vec2 r = p - vec2(140.0, 152.0);
		float ray = step(61.0, length(r)) * step(p.y, 176.0) * step(p.x, 290.0) * (1.0 - step(212.0, p.x) * step(117.0, p.y));
		o = normalize(r + vec2(0.001)) * 7.0 * ray * pose * step(0.8, t);
	}
	vec3 s = cardpix(p - o, n) * within(p - o, box);
	float when = ramp(-0.35, 1.8, t);      // 标题一换过来就在，屏上不空着
	if (n > 2.5) { s *= 1.0 - within(p, vec4(40.0, 108.0, 252.0, 324.0)); }      // 铅笔单独画
	float k = when - s.b * 0.95;
	float on = step(0.0, k);
	float fresh = (1.0 - ramp(0.0, 0.10, k)) * on;      // 刚写上去的那一小截偏亮蓝
	vec3 c = bg;
	if (ghost > 0.5) { c = mix(c, vec3(0.30, 0.52, 0.95), cardpix(p, n).r * within(p, box)); }
	c = mix(c, mix(PAPER, vec3(0.55, 0.82, 1.0), fresh), s.r * on);
	c = mix(c, AMBER, s.g * on);
	if (n > 2.5) {              // 铅笔抖两下，自己飞走了
		float fly = max(t - 2.35, 0.0) * live;
		vec2 q = p - vec2(0.75, -0.66) * (fly * fly * 900.0 + (pose * 7.0 - 3.5) * step(1.1, t) * step(t, 2.35));
		vec3 pen = cardpix(q, n) * within(q, vec4(42.0, 110.0, 250.0, 322.0));
		c = mix(c, AMBER, pen.g * step(0.0, when - pen.b * 0.95));
	}
	return c;
}

vec4 hero(vec2 u, float row, float f) {     // 主角动画的一格。row：0 跑、1 飞、2 剑、3 拳；f：第几格
	if (inside(u, vec2(1.75, 0.985)) < 0.5) { return vec4(0.0); }
	f = floor(clamp(f, 0.0, 15.0));
	vec2 at = vec2(mod(f, 8.0), row * 2.0 + floor(f / 8.0));
	return TEX(t_hero, (at + u / vec2(3.5556, 2.0) + 0.5) / 8.0);
}

vec3 street(vec3 c, vec2 u, float go, float base, float cells, vec3 col) {      // 一排楼的剪影，往左退
	float x = (u.x + go) * cells;
	float n = floor(x);
	float top = base - 0.16 - 0.52 * hash1(vec2(mod(n, 32.0), cells));
	float k = step(top, u.y);
	vec2 w = fract(vec2(x * 4.0, u.y * 9.0));
	vec3 lamp = mix(col, PAPER, 0.42 * step(0.30, w.x) * step(w.x, 0.72) * step(0.35, w.y) * step(w.y, 0.75) * step(top + 0.05, u.y) * step(0.45, hash1(floor(vec2(x * 4.0, u.y * 9.0)))));
	return mix(c, lamp, k);
}

vec3 action(vec2 u, float n, float t, vec3 bg) {     // 主角的四段：上学快迟到了 / 剑 / 飞 / 拳
	float live = 1.0 - calm;
	vec4 h;
	if (n < 1.5) {
		vec3 c = mix(bg, vec3(0.640, 0.860, 1.0), ramp(-1.0, 0.7, u.y));
		c = street(c, u, t * 0.5, 0.62, 2.5, vec3(0.240, 0.470, 0.900));
		c = street(c, u, t * 1.5, 0.92, 1.6, vec3(0.110, 0.270, 0.740));
		c = mix(c, vec3(0.040, 0.080, 0.260), step(0.70, u.y));
		c = mix(c, AMBER, step(0.80, u.y) * step(u.y, 0.86) * step(0.45, fract(u.x * 0.8 + t * 3.0)));
		h = hero(vec2(u.x + 0.25 * sin(t * 1.5708), u.y), 0.0, mod(t * 30.0, 16.0) * live);
		return mix(c, h.rgb, h.a);
	}
	if (n < 3.5) {
		float y = u.x * 0.55 + u.y;
		vec3 c = bg * (1.0 + 0.34 * step(0.5, fract(y * 0.8 - t * 0.5)));
		float beat = mod(t, 1.3333);
		c = mix(c, vec3(0.30, 0.58, 1.0), smoothstep(0.020, 0.0, abs(fract(y * 1.6 - t * 1.5) - 0.5)) * step(0.86, beat) * step(beat, 1.12));
		h = hero(u * 0.94, 2.0, beat * 12.5 * live + 3.0 * calm);
		return mix(c, h.rgb, h.a);
	}
	if (n < 5.5) {
		vec3 c = mix(vec3(0.090, 0.330, 0.860), vec3(0.420, 0.760, 1.0), ramp(-1.0, 1.0, u.y));
		for (int i = 0; i < 4; i++) {        // 云一团一团往后退，越近越快
			float j = float(i);
			float x = mod(u.x + t * (0.75 + 0.5 * j) + j * 1.7, 4.0 + j) - 2.0 - j * 0.5;
			vec2 q = vec2(x, u.y - (0.78 - 0.55 * hash1(vec2(j, 3.0)) * (2.0 - j)));
			float d = min(length(q * vec2(0.8, 1.5)) - 0.26, min(length((q - vec2(0.27, 0.05)) * vec2(0.9, 1.6)) - 0.20, length((q + vec2(0.28, -0.06)) * vec2(0.9, 1.7)) - 0.18));
			c = mix(c, mix(vec3(0.700, 0.880, 1.0), PAPER, 0.3 * j), smoothstep(0.015, 0.0, d));
		}
		float line = hash1(vec2(floor(u.y * 34.0), 2.0));
		c = mix(c, PAPER, 0.75 * step(0.80, line) * step(0.72, fract(u.x * 0.35 + t * (1.0 + floor(line * 3.0)) + line * 9.0)));
		vec2 q = u * 0.80 - vec2(0.10 * sin(t * 3.1416), 0.10 * sin(t * 1.5708));
		c = mix(c, AMBER, smoothstep(0.045, 0.030, abs(q.y - 0.05 - 0.05 * sin(q.x * 7.0 + t * 12.566))) * step(q.x, -0.30) * ramp(-2.2, -0.4, q.x));
		h = hero(q, 1.0, mod(t * 16.0, 16.0) * live);
		return mix(c, h.rgb, h.a);
	}
	float beat = mod(t, 1.3333);
	vec2 q = u - vec2(0.45, 0.02);
	float ray = fract(atan(q.y, q.x + 0.0001) / TAU2 * 14.0 + t * 0.25);
	vec3 c = bg * (0.82 + 0.36 * step(0.5, ray));
	float hit = beat > 0.79 ? beat - 0.79 : beat > 0.525 ? beat - 0.525 : beat > 0.325 ? beat - 0.325 : beat > 0.125 ? beat - 0.125 : 9.0;
	c = mix(c, vec3(0.55, 0.80, 1.0), smoothstep(0.05, 0.0, abs(length(q) - hit * 5.0) - 0.06) * step(hit, 0.5) * (1.0 - hit * 2.0) * live);
	h = hero(u * 0.94, 3.0, min(beat, 1.119) * 14.286 * live + 2.0 * calm);
	return mix(c, h.rgb, h.a);
}

vec3 channel(vec2 u, float px, float zoomin, float at) {
	float n = floor(at / 4.0);
	float t = at - n * 4.0;
	float live = 1.0 - calm;
	float before = ramp(3.72, 4.0, t) * live;               // 换台前后各乱一下，正好在整点换
	float after = (1.0 - ramp(0.0, 0.26, t)) * live * step(AIR + 2.0, clock);     // 第一次是从开场的台标直接接过来的，不能乱
	float jam = max(max(before * before, after * 0.5), cut * 0.8);
	u.y += after * after * 0.55;
	u.x += (hash1(vec2(floor(u.y * 20.0), floor(loopt * 24.0))) - 0.5) * jam * 0.5;
	vec3 c = plate(n);
	if (n < 0.5) {
		float ring = heart(u * 0.30 + vec2(0.0, 0.075)).y;
		c *= 1.0 + 0.13 * ease(AIR, AIR + 1.0, clock) * step(0.5, fract(ring / 0.0165 + t * 0.5)) * step(-0.049, ring);
		c = lockup(c, u / zoomin, px / zoomin, 9.0, vec3(0.040, 0.100, 0.330), (t - 1.55) * step(AIR + 1.0, clock) * live);
	} else if (mod(n, 2.0) > 0.5) {
		c = action(u, n, t, c);
	} else {
		c = cardpic(u, n * 0.5, t, c);
	}
	c = mix(c, vec3(0.20, 0.32, 0.52) * (0.25 + 1.2 * snow(u, loopt)), max(max(before * before * 0.85, after * 0.35), cut * 0.95));
	return mix(c, vec3(0.10, 0.15, 0.27) * (0.5 + 0.9 * snow(u, loopt * live)), lost * 0.93);
}

// ---- 涩谷。u：大屏平面坐标，顺着单应矩阵换到底图上
vec3 city(vec2 u) {
	vec3 q = vec3(u, 1.0);
	vec2 w = vec2(dot(vec3(0.114040, 0.026011, 0.603105), q), dot(vec3(0.011561, 0.081000, 0.430541), q)) / dot(vec3(0.044063, 0.021596, 1.000000), q);
	vec2 uv = clamp(w / vec2(ASPECT, 1.0), vec2(0.002), vec2(0.998));
	float live = 1.0 - calm;
	vec3 g = TEX(t_guide, uv).rgb;
	float turn = TAU2 * loopt / LOOP;
	// 镜头轻轻晃：比大屏近的多走一点，远的少走一点；云自己慢慢淌
	uv += (g.r - 0.53) * vec2(sin(turn * 2.0), 0.4 * sin(turn * 4.0)) * 0.0055 * live * (1.0 - g.g);
	uv += g.g * vec2(0.0075 * sin(turn + uv.y * 5.0 + uv.x * 3.0), 0.0025 * sin(turn * 2.0 + uv.x * 14.0)) * live;
	// 一轮循环过一天：早 → 午 → 晚 → 早
	float k = loopt / LOOP * 3.0;
	float go = ease(0.70, 1.0, fract(k));
	vec3 c;
	float dusk;
	if (k < 1.0) { c = TEX(t_morning, uv).rgb; if (go > 0.0) { c = mix(c, TEX(t_noon, uv).rgb, go); } dusk = 0.0; }
	else if (k < 2.0) { c = TEX(t_noon, uv).rgb; if (go > 0.0) { c = mix(c, TEX(t_evening, uv).rgb, go); } dusk = go; }
	else { c = TEX(t_evening, uv).rgb; if (go > 0.0) { c = mix(c, TEX(t_morning, uv).rgb, go); } dusk = 1.0 - go; }
	// 晚上的窗：一格一格偶尔暗一下；招牌亮一点点
	float who = hash1(floor(uv * vec2(190.0, 84.0)));
	c *= 1.0 - 0.45 * dusk * step(0.6, g.b) * step(0.84, who) * step(0.5, fract(who * 7.0 + loopt / LOOP * 4.0)) * live;
	c += c * min(g.b * 2.0, 1.0) * dusk * 0.22;
	c = mix(vec3(dot(c, vec3(0.30, 0.59, 0.11))), c, 1.10);      // 压过扫描线会显灰，颜色提一点
	// 三块大屏照亮自己那面墙
	vec2 d0 = max(abs(u) - LED, 0.0);
	vec2 d1 = max(abs(u - LED_A.xy) - LED_A.zw, 0.0);
	vec2 d2 = max(abs(u - LED_B.xy) - LED_B.zw, 0.0);
	vec3 now = floor(mod(show + vec3(0.0, LATE_A, LATE_B), LOOP) / 4.0);
	vec3 lamp = plate(now.x) * exp(-dot(d0, d0) * 2.2) + 0.7 * plate(now.y) * exp(-dot(d1, d1) * 6.0) + 0.7 * plate(now.z) * exp(-dot(d2, d2) * 6.0);
	c += lamp * mix(0.05, 0.34, dusk) * step(-3.4, u.x) * step(u.x, 3.2) * step(-1.7, u.y) * (1.0 - 0.8 * lost);
	// 早到的同学从楼顶上空飞过去，每轮两次
	for (int i = 0; i < 2; i++) {
		float run = fract(loopt / LOOP * 2.0 + float(i) * 0.31 + 0.12) * 3.4;
		if (run > 1.2 || calm > 0.5) { continue; }
		vec2 a = vec2(-0.25 + run * 2.6, 0.285 - 0.17 * run + 0.13 * run * run - float(i) * 0.03);
		vec2 v = normalize(vec2(2.6, -0.17 + 0.26 * run));
		vec2 d = w - a;
		vec2 l = vec2(dot(d, v), d.y * v.x - d.x * v.y);
		if (abs(l.y) > 0.045 || l.x > 0.06 || l.x < -0.42) { continue; }
		float tail = ramp(-0.42, -0.02, l.x) * step(l.x, -0.02);
		c = mix(c, vec3(1.0), 0.80 * tail * tail * smoothstep(0.0035, 0.0010, abs(l.y - 0.006)));
		c = mix(c, AMBER, tail * smoothstep(0.0026, 0.0012, abs(l.y + 0.002 - 0.004 * sin(l.x * 110.0 + TAU2 * loopt * 1.5))) * step(-0.12, l.x));
		vec4 h = hero(l / 0.052, 1.0, mod(loopt * 16.0, 16.0));
		c = mix(c, h.rgb * mix(1.0, 0.72, dusk), h.a);
	}
	return c;
}
#endif

// ---- 整屏的老显像管味道：扫描线、慢慢往下走的亮带、极轻的闪、四角压暗。只是乘一个数，不多读贴图
float crt(vec2 at, float near) {
	float period = max(3.0, res.y / 270.0);
	float live = 1.0 - calm;
	float m = 1.0 - mix(0.20, 0.085, near) * (0.5 + 0.5 * cos(at.y / period * TAU2));
	// 开场里亮带走快一点，停在哪张卡上都按 1.7 秒的整拍走，接得上
	float roll = fract(at.y / res.y - (clock < AIR ? (clock - AIR + idle) / 1.7 : loopt * 0.25));
	m *= 1.0 + mix(0.07, 0.045, near) * smoothstep(0.78, 1.0, roll) * live;
	m *= 1.0 - (clock < AIR ? 0.045 * hash1(vec2(floor((clock + idle) * 13.0), 5.0)) : 0.018 * hash1(vec2(floor(loopt * 15.0), 5.0)) * near) * live;
	vec2 r = at / res - 0.5;
	return m * (1.0 + 0.055 * near) * (1.0 - 0.36 * near * pow(dot(r, r) * 2.0, 1.6));      // 扫描线吃掉的亮度补回来
}

vec4 boot(vec2 at) {        // at：像素，左上角为原点
	float asp = res.x / res.y;
	float live = 1.0 - calm;
	if (clock < AIR) {
#ifndef ROOM
		vec3 c = intro((at / res - 0.5) * vec2(asp, 1.0) * 2.0, 2.0 / res.y, asp) * crt(at, 0.0);
		c += COBALT * 0.028 * smoothstep(0.72, 1.0, fract(at.y / res.y - (clock - AIR + idle) / 1.7)) * step(0.8, clock) * live;      // 黑底上也看得见那条亮带
		if (calm > 0.5) { c *= 1.0 - ramp(AIR - 0.40, AIR - 0.02, clock); }
		return vec4(clamp(c, 0.0, 1.0), 1.0);
#endif
	}
#ifndef INTRO
	vec2 spot = at;
	// 偶尔信号打个嗝：几条横带错开一下，一轮两次
	float gap = min(abs(loopt - 13.3), abs(loopt - 27.25));
	if (gap < 0.13 && leave <= 0.0) {
		float band = floor(at.y / res.y * 17.0);
		float s = floor(loopt * 20.0);
		spot.x += (hash1(vec2(band, s)) - 0.5) * step(0.62, hash1(vec2(s, band))) * 0.035 * res.x * live;
	}
	vec3 q = vec3((spot / res - 0.5) * vec2(asp, 1.0), 1.0);
	vec3 h = vec3(dot(cam_x, q), dot(cam_y, q), dot(cam_z, q));
	vec2 u = h.xy / h.z;
	float px = grain / res.y;
	float a = 1.0;
	vec3 c = vec3(0.0);
	// 落在哪块屏上
	vec2 e0 = LED - abs(u);
	vec2 e1 = LED_A.zw - abs(u - LED_A.xy);
	vec2 e2 = LED_B.zw - abs(u - LED_B.xy);
	float cover = clamp(min(e0.x, e0.y) / px + 0.5, 0.0, 1.0);
	float small = clamp(max(min(e1.x, e1.y), min(e2.x, e2.y)) / px + 0.5, 0.0, 1.0);
	if (cover < 1.0) { c = city(u); }
	float glass = 0.0;       // 这一点透出游戏的程度
	float dots = 1.0;
	if (cover + small > 0.0) {      // 一个点只会落在一块屏上，节目只算一遍
		float main1 = step(small, cover);
		vec4 at1 = main1 > 0.5 ? vec4(0.0, 0.0, 1.0, 0.0) : u.x > 0.0 ? vec4(LED_A.xy, LED_A.w, LATE_A) : vec4(LED_B.xy, LED_B.w, LATE_B);
		vec2 p = (u - at1.xy) / at1.z;
		float pp = px / at1.z;
		vec3 s = channel(p, pp, mix(1.18, mix(min(1.0, asp / 1.12) * 1.8 / max(1.8, asp) * 0.97, 1.18, wide), main1), mod(show + at1.w, LOOP));
		// 离场：先雪花，大屏再一行行换成游戏
		s = mix(s, vec3(0.30, 0.44, 0.68) * (0.3 + 1.1 * snow(p, loopt)), ramp(0.0, 0.10, leave) * live * 0.9);
		float row = hash1(vec2(floor(u.y * 42.0), 9.0));
		glass = ramp(row * 0.6, row * 0.6 + 0.4, ramp(0.10, 0.28, leave)) * live * cover * main1;
		// 灯珠：凑近了才看得出来，贴到脸上（和开场、游戏接住的那一刻）又没了
		vec2 dot2 = cos(u * 90.0 * TAU2 * 0.5);
		// 离场时不要：它只会压暗，推到一半游戏画面会先暗一下再亮回来。拉远时把压掉的亮度补给节目
		float grid = ramp(2.6, 6.0, 0.0222 / px) * ease(0.0, 0.16, wide) * (1.0 - ramp(0.0, 0.3, leave));
		s /= 1.0 - 0.21 * grid;
		dots = 1.0 - 0.42 * grid * (0.5 + 0.25 * (dot2.x + dot2.y));
		c = mix(c, s * dots, max(cover, small));
	}
	float tube = mix(1.0, crt(at, clamp(wide, 0.0, 1.0)), 1.0 - ramp(0.62, 1.0, leave) * live);
#ifdef GAME
	if (glass > 0.0) { c = mix(c, GAME(u * fit / vec2(asp, 1.0) + 0.5) * dots, glass); }
	c *= tube;
#else
	// 网页的游戏画布在这一层底下：透出去的地方只留扫描线和灯珠那点暗
	a = 1.0 - glass * clamp(tube * dots, 0.0, 1.0);
	c = c * tube * (1.0 - glass) / max(a, 0.001);
#endif
	if (calm > 0.5) {           // 减少动态效果：不推拉，淡出淡入
		c *= ramp(AIR + 0.02, AIR + 0.60, clock);
		a *= 1.0 - ease(0.05, 0.95, leave);
	}
	return vec4(clamp(c, 0.0, 1.0), a);
#else
	return vec4(0.0, 0.0, 0.0, 1.0);
#endif
}

void fragment() {
	COLOR = boot(UV * res);
}
