// PH-01 手机系统 · 进车库的转场（负责人 2026-12-17 给的参考视频）：一整张全屏片，参数全由 scripts/phone/ph_wipe.gd 按时间轴喂。
// 斜向（「\」方向）的淡白光楔先扫过 → 深橄榄底 + 两道黑粗带 + 白细线从右往左盖满 → 中间浮出几圈金色虚线环，
// 两根白线从斜着转平、往中间收成一条横带（带里是城市天际线剪影，字由脚本画在上面）→ 圆孔从中间张开（孔沿一圈白环）露出车库。
// 回到世界用同一套：盖满后尾沿（tail）接着往左扫走。只用 2D 着色器，两档渲染器一样（2D 颜色不过线性空间）。
shader_type canvas_item;

uniform float asp = 1.78;          // 宽 / 高
uniform float front = 2.0;         // 盖住的区域：s > front
uniform float tail = 9.0;          //            且 s < tail
uniform float lightf = 2.0;        // 淡白光楔的前沿
uniform float bands = 1.0;         // 前沿 / 尾沿那几道黑带白线的浓度
uniform float rings = 0.0;         // 金色虚线环（0~1）
uniform float ring_t = 0.0;
uniform float st_ang = 0.9;        // 两根白线的方向角（弧度，0 = 水平）
uniform float st_off = 0.35;       // 两根白线离中心多远
uniform float st_a = 0.0;
uniform float band_a = 0.0;        // 横带（天际线）
uniform float iris = -1.0;         // 圆孔半径（< 0 = 没有孔）

float hash(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

vec4 over(vec4 dst, vec3 c, float a) {
	return vec4(c * a + dst.rgb * (1.0 - a), a + dst.a * (1.0 - a));
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(asp, 1.0);
	float s = p.x - 0.8 * p.y;
	float aa = max(fwidth(s), 0.0008) * 1.2;
	vec4 o = vec4(0.0);
	// ---- 淡白光楔（在盖布前面跑）----
	float lw = smoothstep(lightf - aa, lightf + aa, s) * (1.0 - smoothstep(lightf + 0.42, lightf + 0.62, s));
	o = over(o, vec3(1.0), lw * 0.26);
	// ---- 盖布：深橄榄底，四周压暗 ----
	float cov = smoothstep(front - aa, front + aa, s) * (1.0 - smoothstep(tail - aa, tail + aa, s));
	float r = length(p);
	vec3 bg = mix(vec3(0.205, 0.19, 0.135), vec3(0.055, 0.052, 0.045), clamp(r * 1.25, 0.0, 1.0));
	// 背景上淡淡的斜纹
	bg += vec3(0.012) * step(0.5, fract((p.x + p.y * 0.8) * 9.0));
	vec3 c = bg;
	// 金色虚线环
	if (rings > 0.0) {
		float ang = atan(p.y, p.x);
		for (int i = 0; i < 3; i++) {
			float rr = 0.17 + 0.075 * float(i);
			float dir = (i == 1) ? -1.0 : 1.0;
			float dash = step(0.38 + 0.12 * float(i), fract(ang / 6.2831853 * (24.0 + 12.0 * float(i)) + ring_t * 0.06 * dir));
			float w = (i == 0) ? 0.0035 : 0.0022;
			float ln = 1.0 - smoothstep(w, w + aa, abs(r - rr));
			c = mix(c, vec3(0.78, 0.62, 0.32), ln * dash * rings * (0.55 - 0.12 * float(i)));
		}
		// 中心一层暗盘
		c = mix(c, vec3(0.03, 0.03, 0.025), (1.0 - smoothstep(0.12, 0.2, r)) * 0.35 * rings);
	}
	// 横带：天际线剪影（两根白线收平以后，夹在中间）
	if (band_a > 0.0) {
		float hh = max(st_off, 0.001);
		float inb = 1.0 - smoothstep(hh - aa, hh + aa, abs(p.y));
		float ex = 1.0 - smoothstep(0.35, 0.62, abs(p.x));
		vec3 bc = mix(vec3(0.13, 0.12, 0.09), vec3(0.06, 0.058, 0.05), 0.5 + 0.5 * p.y / hh);
		float cell = floor(p.x * 46.0);
		float bh = (0.25 + 0.75 * hash(cell)) * (0.55 + 0.45 * ex);
		float sky = step(hh - bh * hh * 1.7, p.y) * ex;
		bc = mix(bc, vec3(0.02, 0.02, 0.018), sky * 0.9);
		c = mix(c, bc, inb * band_a);
	}
	// 两根白线（斜 → 平）
	if (st_a > 0.0) {
		vec2 n = vec2(-sin(st_ang), cos(st_ang));
		float d = dot(p, n);
		float w = 0.0045;
		float l1 = 1.0 - smoothstep(w, w + aa, abs(d - st_off));
		float l2 = 1.0 - smoothstep(w, w + aa, abs(d + st_off));
		c = mix(c, vec3(1.0), max(l1, l2) * st_a);
	}
	// 前沿后面：两道黑粗带 + 两根白细线（参考视频第二段）
	float bk = 0.0;
	bk = max(bk, step(front + 0.04, s) * step(s, front + 0.22));
	bk = max(bk, step(front + 0.36, s) * step(s, front + 0.44));
	bk = max(bk, step(tail - 0.2, s) * step(s, tail - 0.04));
	c = mix(c, vec3(0.012), bk * bands);
	float wl = 0.0;
	wl = max(wl, 1.0 - smoothstep(0.006, 0.006 + aa, abs(s - front - 0.29)));
	wl = max(wl, 1.0 - smoothstep(0.012, 0.012 + aa, abs(s - front - 0.56)));
	wl = max(wl, 1.0 - smoothstep(0.008, 0.008 + aa, abs(s - tail + 0.3)));
	c = mix(c, vec3(1.0), wl * bands);
	// 圆孔：孔里透明，孔沿两圈白环
	if (iris >= 0.0) {
		float hole = 1.0 - smoothstep(iris - aa * 2.0, iris + aa * 2.0, r);
		cov *= 1.0 - hole;
		float rw = 0.008 + 0.014 * clamp(iris, 0.0, 1.0);
		float ring1 = 1.0 - smoothstep(rw, rw + aa * 2.0, abs(r - iris - rw));
		float ring2 = 1.0 - smoothstep(0.003, 0.003 + aa * 2.0, abs(r - iris * 0.9));
		c = mix(c, vec3(1.0), ring1);
		o = over(o, vec3(1.0), ring2 * 0.55 * (1.0 - smoothstep(0.9, 1.2, iris)));
		cov = max(cov, ring1 * step(0.0, iris));
	}
	o = over(o, c, cov);
	COLOR = vec4(o.rgb / max(o.a, 0.0001), o.a);
}
