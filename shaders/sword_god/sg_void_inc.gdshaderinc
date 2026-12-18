// 二阶段的虚空：天（地平线上的光门 + 一层套一层的同心拱环 + 星）和水面（镜子一样映着天）。
// 天球、水面、空间消融三个着色器都调同一套函数，所以「城市化没」到「真的换了场景」之间没有接缝。
uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform vec3 gate = vec3(0.0, 0.22, 1.0);        // 门在哪个方向（单位向量）
uniform float gate_k = 1.0;                      // 门点亮了多少
uniform float mood = 0.0;                        // 0 紫 → 1 血（三阶段）
uniform float vt = 0.0;
uniform float floor_y = 0.0;
uniform float mirror = 1.0;                      // 水面映不映天
uniform bool lite = false;

float vd_h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453); }
vec3 vd_mood(vec3 c) {                           // 换成血色
	// 按明暗走：黑 → 暗血 → 赤 → 金白
	float l = dot(max(c, vec3(0.0)), vec3(0.40, 0.36, 0.24));
	vec3 r = mix(vec3(0.045, 0.004, 0.022), vec3(0.50, 0.030, 0.062), smoothstep(0.05, 0.52, l));
	r = mix(r, vec3(0.98, 0.24, 0.12), smoothstep(0.50, 0.78, l));
	r = mix(r, vec3(1.0, 0.86, 0.62), smoothstep(0.74, 1.0, l));
	return mix(c, r, mood);
}

// 输出前压深：上面的颜色按屏幕上看到的样子配，引擎还会再提亮一遍
uniform bool srgb_out = false;                  // 兼容档（网页）：引擎不再提亮，这里直接按屏幕上的样子出
vec3 vd_out(vec3 c) { return pow(max(c, vec3(0.0)), vec3(srgb_out ? 0.80 : 1.75)); }

// 2026-12-17 负责人给参考图重做远景：地平线上一道白炽的门，外面一层套一层的同心拱环往外、往上铺开，像一条光的隧道；
// 每一道环是一条干净的带子（里缘一根细亮线 + 几根细纹 + 往外淡下去的粉紫光），越往外越大、越暗、越偏蓝；
// 环和环之间是深蓝的天。不要满天断开的碎弧、不要乱飘的星云、不要竖光柱 —— 远景要干净。
// detail：1 全要；0 = 水里的倒影，省掉星和细纹
const float VD_R0 = 0.19;                        // 门（最里那一圈）的角半径
const float VD_G = 1.30;                         // 一圈比一圈大多少（等距排开的拱从远处看就是这个比例）
vec3 void_sky(vec3 rd, float detail) {
	vec3 gx = normalize(cross(vec3(0.0, 1.0, 0.0), gate));
	vec3 gy = cross(gate, gx);
	float cg = clamp(dot(rd, gate), -1.0, 1.0);
	float th = acos(cg);
	vec2 q = vec2(dot(rd, gx), dot(rd, gy));
	float an = atan(q.y, q.x) / 6.2831853;
	float up = clamp(rd.y, 0.0, 1.0);
	float nr = exp(-th * 1.6);
	// 底色：天顶墨蓝，往下深紫；靠门那一片微微发亮
	vec3 c = mix(vec3(0.13, 0.085, 0.34), vec3(0.022, 0.026, 0.11), smoothstep(0.02, 0.75, up));
	c += vec3(0.30, 0.14, 0.50) * nr * 0.55;
	// 很淡的星云，只在高处、只给一点层次
	vec2 sv = rd.xz / (abs(rd.y) + 0.55);
	float n1 = texture(nz_a, sv * 0.18 + vec2(vt * 0.002, 0.0)).r;
	c += vec3(0.10, 0.12, 0.40) * smoothstep(0.50, 0.85, n1) * smoothstep(0.15, 0.6, up) * 0.35;
	// 地平线：左右一条粉色的光带
	float hz = exp(-abs(rd.y) * 55.0);
	c += vec3(0.85, 0.22, 0.62) * hz * (0.30 + 0.35 * (1.0 - nr)) * gate_k;
	// 拱环：按角半径取对数，一圈一圈等比排开；边缘随时间轻轻起伏，像水里的光
	float wob = (texture(nz_b, vec2(an * 2.0 + vt * 0.004, th * 0.9 - vt * 0.01)).r - 0.5) * 0.035;
	float x = log(max(th + wob * th, 1e-4) / VD_R0) / log(VD_G);
	if (x > 0.0) {
		float id = floor(x);
		float f = fract(x);
		float h = vd_h(vec2(id, 5.3));
		float b = exp(-id * 0.30) * (0.75 + 0.35 * h);              // 越往外越暗
		vec3 inner = mix(vec3(1.0, 0.80, 0.98), vec3(0.95, 0.45, 0.90), smoothstep(0.0, 3.0, id));
		vec3 outer = mix(vec3(0.82, 0.34, 0.88), vec3(0.36, 0.30, 0.92), smoothstep(1.0, 7.0, id));
		// 里缘一束细亮线（最清楚的一笔）：一根最亮，后面跟着几根渐暗的
		float edge = exp(-f * 110.0) + exp(-abs(f - 0.055) * 200.0) * 0.55 + exp(-abs(f - 0.11) * 220.0) * 0.35 + exp(-abs(f - 0.18) * 240.0) * 0.2;
		// 带子本身：从里缘往外淡，占一圈的四成；里面有水波一样的明暗
		float wv = texture(nz_a, vec2(an * 6.0 + id * 0.37 + vt * 0.006, f * 1.6 + id * 0.21 - vt * 0.01)).r;
		float band = exp(-f * 3.6) * smoothstep(0.62, 0.28, f) * (0.65 + 0.7 * wv);
		vec3 bc = mix(inner, outer, smoothstep(0.0, 0.45, f));
		c += bc * band * b * 0.62 * gate_k;
		c += mix(vec3(1.0, 0.90, 1.0), inner, 0.45) * edge * b * 1.15 * gate_k;
		if (detail > 0.5 && !lite) {
			// 带子里几根很细的纹，各自略带一点虹彩
			float fs = f * 26.0;
			float st = smoothstep(0.16, 0.0, abs(fract(fs) - 0.5)) * step(f, 0.42) * step(0.5, vd_h(vec2(id, floor(fs))));
			vec3 iris = 0.6 + 0.4 * cos(6.2831 * (vec3(0.0, 0.33, 0.67) + f * 2.0 + id * 0.17));
			c += iris * st * b * 0.18 * gate_k;
		}
		// 拱和拱之间压暗一点，带子才分得开
		c *= 1.0 - smoothstep(0.55, 0.95, f) * 0.18;
	}
	// 门：一圈白炽的厚光环 + 里面一汪深蓝 + 环边上细细的电光
	float gr = VD_R0;
	float d = th - gr;
	vec3 hot = vec3(1.0, 0.95, 1.0);
	float open = smoothstep(0.0, 0.5, gate_k);
	float gw = texture(nz_b, vec2(an * 3.0 + vt * 0.02, 0.3 + vt * 0.03)).r;
	float ringd = abs(d + (gw - 0.5) * 0.006);
	c += hot * (exp(-ringd * 170.0) * 1.5 + exp(-abs(d - 0.022) * 240.0) * 0.45) * gate_k;
	c += vec3(1.0, 0.62, 0.98) * exp(-ringd * 36.0) * 0.45 * gate_k;
	c += vec3(0.62, 0.32, 1.0) * exp(-max(d, 0.0) * 9.0) * 0.30 * gate_k;
	if (d < 0.0) {
		float ir = th / gr;
		float sw = texture(nz_b, vec2(an * 2.0 + ir * 0.6 - vt * 0.02, ir * 0.8 - vt * 0.04)).r;
		vec3 in_ = mix(vec3(0.20, 0.22, 0.62), vec3(0.05, 0.07, 0.24), smoothstep(0.2, 1.0, 1.0 - ir));
		in_ += vec3(0.30, 0.34, 0.80) * smoothstep(0.55, 0.85, sw) * 0.45;
		float bolt = smoothstep(0.035, 0.0, abs(texture(nz_a, vec2(an * 7.0 + vt * 0.05, ir * 0.5)).r - 0.5)) * smoothstep(0.55, 0.95, ir);
		in_ += vec3(0.85, 0.85, 1.0) * bolt * 0.9;
		c = mix(c, in_, 0.92 * open);
		c += hot * smoothstep(0.75, 1.0, ir) * 0.35 * open;
	}
	if (detail > 0.5) {
		vec2 sp = rd.xz / (1.0 + abs(rd.y)) * 74.0;
		vec2 si = floor(sp);
		float sh = vd_h(si);
		float sd2 = length(fract(sp) - 0.5 - (vec2(vd_h(si + 7.3), vd_h(si + 3.1)) - 0.5) * 0.7);
		float tw = 0.55 + 0.45 * sin(vt * (1.0 + sh * 3.0) + sh * 40.0);
		c += vec3(0.92, 0.90, 1.0) * step(0.90, sh) * (smoothstep(0.10, 0.0, sd2) + 0.20 * smoothstep(0.34, 0.0, sd2)) * tw * smoothstep(0.05, 0.3, rd.y);
	}
	return vd_mood(c);
}

vec3 void_floor(vec3 wp, vec3 rd, vec3 cam) {
	float dist = length(wp - cam);
	float lod = 1.0 / (1.0 + dist * 0.012);
	vec2 r1 = texture(nz_a, wp.xz * 0.018 + vec2(vt * 0.010, vt * 0.006)).rb - 0.5;
	vec2 r2 = texture(nz_b, wp.xz * 0.071 - vec2(vt * 0.014, 0.0)).rg - 0.5;
	vec2 nn = (r1 * 0.16 + r2 * 0.09) * lod;
	vec3 n = normalize(vec3(nn.x, 1.0, nn.y));
	vec3 rr = reflect(rd, n);
	rr.y = abs(rr.y) + 0.004;
	rr = normalize(rr);
	float fres = pow(1.0 - clamp(-rd.y, 0.0, 1.0), 3.0);
	vec3 deep = vd_mood(vec3(0.050, 0.030, 0.150));
	vec3 c = deep;
	c = mix(c, void_sky(rr, 0.0), (0.30 + 0.62 * fres) * mirror);
	c += vd_mood(vec3(0.40, 0.24, 0.78)) * smoothstep(0.20, 0.42, r2.x + r1.y * 0.5) * 0.16 * lod;      // 水面碎光
	float far = smoothstep(180.0, 1300.0, dist);
	return mix(c, void_sky(normalize(vec3(rd.x, 0.004, rd.z)), 0.0), far);
}
