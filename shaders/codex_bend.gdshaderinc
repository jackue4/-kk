// 上古传承 · 图鉴古卷（2026-11-30，scripts/inherit/codex_book.gd）共用的两样：纸页怎么弯、案头的灯怎么照。
// 书脊沿 z 轴躺在 x = 0；一张纸在「纸面坐标」里是 x = 离书脊多远（0..PAGE_W）、y = 离纸面多高（正 = 正面那一侧）、z = 沿书脊（上 = -z）。
// turn 0 = 平躺在右边（正面朝上），1 = 翻到了左边（背面朝上）；纸是一段圆弧：书脊那头的角度 = turn·π，到外沿再多弯 bend（带符号，翻得快时外沿拖在后面），
// skew = 下角先起来一点（翻书是捏着角翻的）。h0 / h1 = 右 / 左两叠纸的高度：贴着书脊是 0，往外很快升到叠高（摊开的书中缝是陷下去的）。
// 颜色都按屏幕色写，出口 to_out() 桌面渲染器再转线性（网页那一档引擎自己转）。

const float PAGE_W = 3.0;
const float PAGE_H = 4.0;
const float GUT = 0.34;
const vec3 LAMP = vec3(-5.4, 6.2, -4.2);

uniform float turn = 0.0;
uniform float bend = 0.0;
uniform float skew = 0.0;
uniform float h0 = 0.0;
uniform float h1 = 0.0;

vec3 codex_bend(vec3 p, out vec3 n) {
	float s = max(p.x, 0.0);
	float a = turn * 3.14159265;
	float b = bend + skew * (p.z / PAGE_H) * sin(a);
	float k = b / PAGE_W;
	float ang = a + k * s;
	vec2 q;
	if (abs(k) < 0.002) {
		q = vec2(cos(a), sin(a)) * s;
	} else {
		q = vec2(sin(ang) - sin(a), cos(a) - cos(ang)) / k;
	}
	float hh = mix(h0, h1, turn);
	float e = exp(-s / GUT);
	vec2 tg = normalize(vec2(cos(ang), sin(ang) + hh * e / GUT));
	vec2 nn = vec2(-tg.y, tg.x);
	q.y += hh * (1.0 - e);
	q += nn * p.y;
	n = vec3(nn, 0.0);
	return vec3(q.x, q.y, p.z);
}

vec3 to_out(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

// 这一点受多少光（乘到底色上）：左上一片暖光（近亮远暗）+ 右下来的一点冷的星光 + 一点环境光
// 2026-11-30 用户：「纸上左上角光照的效果过爆了」——原来那一角算出来是 1.3 倍（宣纸直接顶到纯白，卡也被洗白）。
// 现在：暖光压低、衰减放缓（近亮远暗的落差从 3 倍收到 1.6 倍），再过一道肩（0.62 以上慢慢收、封顶 0.95），按最亮的那个通道整体收（暖色不发白）。
// 第三轮（书案换成星空）：窗棂的格子影拿掉了（没有窗了），暖光也不再像灯火那样摇——光源是背景左上那颗亮星。
vec3 codex_lit(vec3 wp, vec3 n, float tm) {
	vec3 l = LAMP - wp;
	float d2 = dot(l, l);
	l *= inversesqrt(d2);
	float warm = max(dot(n, l), 0.0) / (1.0 + d2 / 95.0) * 1.9;
	vec3 m = normalize(vec3(0.5, 0.66, 0.56));
	float cool = max(dot(n, m), 0.0) * 0.24;
	vec3 c = vec3(0.16, 0.155, 0.2) + vec3(1.0, 0.86, 0.66) * warm * 0.94 + vec3(0.5, 0.64, 1.0) * cool;
	float top = max(c.r, max(c.g, c.b));
	if (top > 0.62) {
		c *= (0.62 + 0.33 * (1.0 - exp(-(top - 0.62) / 0.33))) / top;
	}
	return c;
}

// 灯在亮面上的一点高光（卡面 / 金线 / 漆面）
float codex_spec(vec3 wp, vec3 n, vec3 cam, float gloss) {
	vec3 l = normalize(LAMP - wp);
	vec3 v = normalize(cam - wp);
	return pow(max(dot(n, normalize(l + v)), 0.0), gloss);
}
