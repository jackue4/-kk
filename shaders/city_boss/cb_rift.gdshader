// 涩谷 Boss 的天裂（照负责人 2026-12-15 参考图二）：一道撕成四角星的裂口 —— 左右两根很长的尖、往上一根、往下一截短的。
// 里面近黑、翻着靛蓝和品红的星云，越往中心越黑；边是一片片翘起来的碎茬，两层错开，茬口上爬着蓝白电丝、跳着电弧、亮点上拉出横向的光丝；后面飘灰蓝的烟。
// 开的过程分开给：crack（空间先裂出细纹）→ tear（横着一截一截地撕）→ strain（撑开一点，裂口之间还连着一根根丝）→ snap（丝一根根崩断）→ open（整个弹开，能过冲）。
// 方片：p.x −1 ~ 1、p.y −asp ~ asp（脚本把方片缩成 半宽 × 半宽·asp）。bill = 1：正对镜头（天上的小裂口）。bias：往镜头方向挪几米（压在楼前面）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform bool lite = false;
uniform bool bill = false;
uniform float asp = 0.74;
uniform float bias = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float crack = 0.0;
uniform float tear = 1.0;
uniform float open = 1.0;
uniform float strain = 0.0;
uniform float snap = 0.0;
uniform float power = 1.0;      // 电丝的亮度（弹开那一下脚本顶上去）
uniform float heart = 0.0;      // 中心攒着的热光（要打激光了）
uniform float smoke = 1.0;

varying vec3 v_view;

void vertex() {
	vec4 c;
	if (bill) {
		vec2 sc = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
		c = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
		c.xy += VERTEX.xy * sc;
	} else {
		c = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	}
	// 视线在裂口面上的斜率：里面的星云按它错开，看得出有纵深
	vec3 ex = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	vec3 ey = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 ez = cross(ex, ey);
	vec3 vd = normalize(c.xyz);
	float nz = max(abs(dot(vd, ez)), 0.25);
	v_view = bill ? vec3(0.0) : vec3(dot(vd, ex) / nz, dot(vd, ey) / nz, 0.0);
	// 整片用同一个比例往前拉（四个角各拉各的话，透视插值对不上，图案会整个往上飘）
	float mid = length((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	c.xyz *= 1.0 - min(bias / max(mid, 1.0), 0.80);
	POSITION = PROJECTION_MATRIX * c;
	VERTEX = c.xyz;
}

// 三个数一起算的折线噪声
vec3 h3(vec3 n) {
	return fract(sin(n * 12.9898 + 4.1) * 4375.5453);
}

vec3 saw3(vec3 x) {
	vec3 i = floor(x);
	return mix(h3(i), h3(i + 1.0), x - i) - 0.5;
}

// 裂口的形：横着一根长梭 + 竖着一根（上长下短）+ 中间一团。返回离裂口边多远（< 0 在里面）。
// 三层茬口一次算完（x = 裂口本身、y / z = 往外翘的两层）：分三次调会被显卡驱动展开三份，网页第一次进图要多编半秒
vec3 shape(vec2 p, vec3 grow) {
	const vec3 lay = vec3(0.0, 1.0, 2.0);
	float ln = max(tear, 0.001);
	float sx = sign(p.x);
	float up = step(0.0, p.y);
	float ax = abs(p.x);
	float ay = abs(p.y);
	// 横梭：左边稍长；茬口顺着往外斜
	float A = mix(0.84, 0.90, step(p.x, 0.0)) * ln;
	float u = clamp(1.0 - ax / A, 0.0, 1.0);
	float sk = p.x + p.y * sx * 0.55;
	vec3 j = saw3(sk * 9.5 + lay * 17.0 + up * 41.0 + seed) * 1.15 + saw3(sk * 24.0 + lay * 9.0 + up * 13.0) * 0.55;
	j += saw3(sk * 60.0 + lay * 3.0 + up * 7.0) * (lite ? 0.0 : 0.22);
	float H = (0.036 * smoothstep(0.0, 0.30, u) + 0.235 * pow(u, 2.1) * mix(0.72, 1.0, up)) * open + 0.0035 * smoothstep(0.0, 0.08, u);
	vec3 dh = ay - H * max(1.0 + 0.95 * j, vec3(0.12)) - grow * smoothstep(0.0, 0.3, u) * open;
	dh = max(dh, vec3((ax - A) * 0.5));
	// 竖梭：上面高、下面短而宽
	float B = mix(0.44, 0.74, up) * clamp(open, 0.0, 1.15);
	float w = clamp(1.0 - ay / max(B, 0.001), 0.0, 1.0);
	float sk2 = p.y - ax * 0.75 * sign(p.y);
	vec3 j2 = saw3(sk2 * 9.0 + lay * 23.0 + sx * 7.0 + seed * 1.7) * 1.1 + saw3(sk2 * 23.0 + lay * 5.0 + sx * 3.0) * 0.55;
	float W = (0.036 * smoothstep(0.0, 0.3, w) + mix(0.17, 0.165, up) * pow(w, mix(0.8, 1.5, up))) * open;
	vec3 dv = ax - W * max(1.0 + 0.85 * j2, vec3(0.12)) - grow * smoothstep(0.0, 0.3, w) * open;
	dv = max(dv, vec3((ay - B) * 0.6));
	dv += (1.0 - smoothstep(0.02, 0.12, open)) * 0.2;
	// 腋下连起来一点，不是两根棍子交叉
	vec3 f = max(0.07 * open - abs(dh - dv), vec3(0.0));
	return min(dh, dv) - f * f * 2.4 / max(open, 0.05);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, -asp);
	float tk = floor(t * 15.0);
	float edge_f = smoothstep(1.0, 0.94, abs(p.x)) * smoothstep(asp, asp * 0.92, abs(p.y));
	// 晕和烟：往方片边上软软地收掉，看不出方片
	float soft = smoothstep(1.0, 0.35, length(p / vec2(1.0, asp)));
	float act = smoothstep(0.0, 0.03, tear);
	// 边被电打得一跳一跳
	vec2 jit = vec2(cb_h1(tk + 3.0), cb_h1(tk + 9.0));
	float wob = (texture(nz_a, p * 1.1 + jit).r - 0.5) * 0.016 * (0.3 + open);
	vec3 ds = shape(p, vec3(0.0, 0.034, 0.072));
	float d0 = ds.x + wob;
	float d1 = ds.y;
	float d2 = ds.z;
	float r = length(p * vec2(0.75, 1.0));
	vec3 col = vec3(0.0);
	float a = 0.0;

	// ---------- 外面：光被吸暗一圈 + 蓝紫的晕 + 灰蓝的烟 ----------
	float dn = max(d0, 0.0);
	float suck = exp(-dn * 5.5) * 0.60 * min(open * 1.5, 1.0) * soft;
	a = suck;
	col = p_ind * 0.10 * suck;
	float halo = exp(-dn * 11.0);
	col += mix(p_blu, p_vio, 0.45) * halo * 0.50 * act * power * smoothstep(0.0, 0.3, soft);
	float s1 = texture(nz_a, p * vec2(0.8, 0.62) + vec2(seed + t * 0.006, t * 0.035)).r;
	float s2 = texture(nz_a, p * vec2(1.9, 1.3) + vec2(-t * 0.012, t * 0.075) + s1 * 0.12).r;
	float sm = smoothstep(0.50, 0.95, s1 * 0.62 + s2 * 0.62) * exp(-dn * 2.8) * smoothstep(0.0, 0.05, d1) * smoke * min(open, 1.0) * soft;
	col = mix(col, mix(vec3(0.24, 0.27, 0.46), vec3(0.52, 0.60, 0.95), halo) * 0.9, sm * 0.55);
	a = mix(a, 1.0, sm * 0.50);

	// ---------- 翘起来的碎茬：外层暗紫、里层靛蓝，茬面上有顺着撕的纹 ----------
	float g1 = texture(nz_b, vec2(atan(p.y, p.x) * 1.6 + seed, r * 0.5)).g;
	float l2 = cb_st(0.0, -d2) * step(0.03, open);
	float l1 = cb_st(0.0, -d1) * step(0.02, open);
	vec3 f2 = mix(p_ind * 0.40, p_vio * 0.55, cb_st(0.50, g1)) + mix(p_vio, p_lav, 0.3) * exp(-abs(d2) * 90.0) * 0.8;
	vec3 f1 = mix(p_ind * 0.80, mix(p_vio, p_mag, 0.40) * 0.85, cb_st(0.48, g1)) + p_blu * exp(-abs(d1) * 55.0) * 0.9;
	col = mix(col, f2, l2);
	a = max(a, l2);
	col = mix(col, f1, l1);
	a = max(a, l1);

	// ---------- 里面 ----------
	float in0 = cb_st(0.0, -d0);
	if (in0 > 0.001) {
		vec2 q = p + v_view.xy * 0.10;
		// 往中心卷
		float sw = 0.55 / (0.25 + r) + t * 0.05;
		vec2 qr = vec2(q.x * cos(sw) - q.y * sin(sw), q.x * sin(sw) + q.y * cos(sw));
		float n1 = texture(nz_a, qr * 0.9 + vec2(seed, -t * 0.02)).r;
		float n2 = texture(nz_a, qr * 2.1 + vec2(t * 0.03, seed)).r;
		float n3 = texture(nz_a, (p + v_view.xy * 0.22) * 1.5 + vec2(-seed, t * 0.015)).b;
		float neb = n1 * 0.62 + n2 * 0.48;
		float far = smoothstep(0.05, 0.42, r);                       // 中心是黑的
		vec3 ic = p_ind * (0.16 + 0.75 * smoothstep(0.35, 0.8, neb)) * mix(0.10, 1.0, far);
		ic = mix(ic, mix(p_mag, p_vio, 0.30) * 0.95, smoothstep(0.62, 0.80, neb) * 0.85 * far);
		ic += p_mag * smoothstep(0.78, 0.92, neb) * 0.6 * far;
		ic += mix(p_vio, p_blu, 0.4) * n3 * n3 * 0.55 * far;
		ic += vec3(0.85, 0.9, 1.0) * texture(nz_b, p * 1.4 + v_view.xy * 0.35 + seed).a * 0.9 * far;
		// 靠边被电光照亮一条
		ic += mix(p_blu, p_vio, 0.35) * exp(d0 * 26.0) * 0.75;
		// 要开火了：中心一团热光从黑里透出来
		float hr = r / max(0.10 + 0.22 * heart, 0.01);
		vec3 hc = cb_hot(clamp(1.05 - hr * 0.8 + (n2 - 0.5) * 0.7, 0.0, 1.0));
		ic = mix(ic, hc * 1.15, heart * smoothstep(1.35, 0.65, hr + (n1 - 0.5) * 0.8));
		ic += mix(p_mag, p_cor, 0.5) * heart * exp(-r * 4.0) * 0.6;
		col = mix(col, ic, in0);
		a = max(a, in0);
		// 还连着的丝：撑开的时候一根根绷直，再一根根崩断、往两边缩回去
		if (strain > 0.001) {
			float th = 0.0;
			for (int i = 0; i < 9; i++) {
				float fi = float(i);
				float x0 = (fi / 8.0 * 2.0 - 1.0) * 0.62 * tear + (cb_h1(fi + seed) - 0.5) * 0.09;
				float br = cb_h1(fi * 5.1 + seed) * 0.8 + 0.1;             // 第几个断
				float gone = clamp((snap - br) * 5.0, 0.0, 1.0);
				float len = 0.30 * open * pow(max(1.0 - abs(x0) / max(tear * 0.9, 0.01), 0.0), 1.6) + 0.030 * open + 0.008;
				float yy = p.y / len;
				float x = x0 + (cb_h1(fi * 2.3) - 0.5) * 0.10 * yy + sin(yy * 5.0 + t * 40.0 + fi) * 0.0022 * strain + gone * sin(yy * 9.0 + fi) * 0.02;
				float wd = mix(0.0085, 0.0042, strain) * (1.0 + 2.4 * yy * yy);
				float on = step(gone * 1.15, abs(yy) + 0.001 + (1.0 - step(0.001, gone)));
				th = max(th, (smoothstep(wd, wd * 0.25, abs(p.x - x)) + 0.35 * exp(-abs(p.x - x) * 110.0)) * on);
			}
			col = mix(col, mix(p_ice, vec3(1.0), smoothstep(0.4, 0.9, th)) * 1.25, min(th, 1.0) * in0 * strain);
		}
	}

	// ---------- 电：茬口上的蓝白丝 ----------
	float e1 = texture(nz_a, p * 2.3 + jit * 3.0).b;
	float e2 = texture(nz_a, p * 0.9 + vec2(t * 0.05, seed)).r;         // 哪一段亮、哪一段暗
	float seg = smoothstep(0.30, 0.66, e2);
	float df = d0 + (e1 - 0.35) * 0.018;
	float core = exp(-abs(d0) * mix(340.0, 190.0, seg)) + exp(-abs(df) * 260.0) * 0.8;
	float glow = exp(-abs(d0) * 62.0) * (0.35 + 0.85 * seg);
	float blob = smoothstep(0.66, 0.86, texture(nz_a, p * 1.7 + jit.yx * 0.6 + seed).r) * exp(-abs(d0) * 46.0);
	vec3 el = vec3(1.0) * core * (0.55 + 0.75 * seg) + mix(p_blu, p_ice, 0.28) * glow * 1.25 + mix(p_ice, vec3(1.0), 0.5) * blob * 1.5;
	// 外层茬口上断断续续的细线
	el += p_ice * exp(-abs(d1) * 300.0) * smoothstep(0.45, 0.7, e2) * 0.85 * step(0.02, open);
	// 从茬口跳出去的电弧
	float web = texture(nz_a, p * 1.35 + vec2(cb_h1(tk * 0.5 + 1.0), seed)).b;
	el += mix(p_blu, p_ice, 0.6) * smoothstep(0.55, 0.9, web) * exp(-max(d0, 0.0) * 15.0) * step(0.0, d0) * (0.5 + seg) * 1.4;
	el *= act * power * smoothstep(0.0, 0.05, open + 0.03);
	// 亮点上的横向光丝
	float sl = 0.0;
	for (int i = 0; i < 5; i++) {
		if (lite && i > 2) {
			break;
		}
		float fi = float(i);
		float id = fi + floor(t * (2.2 + fi * 0.7)) * 7.0;
		vec2 c = vec2((cb_h1(id + seed) * 2.0 - 1.0) * 0.76 * tear, 0.0);
		float uu = 1.0 - abs(c.x) / 0.86;
		c.y = (cb_h1(id * 1.3) > 0.5 ? 1.0 : -0.85) * (0.036 + 0.225 * pow(max(uu, 0.0), 2.1)) * open;
		float fl = fract(t * (2.2 + fi * 0.7));
		sl += exp(-abs(p.y - c.y) * 190.0) * exp(-abs(p.x - c.x) * 7.5) * (1.0 - fl) * 0.9;
	}
	sl += exp(-abs(p.y) * 150.0) * exp(-abs(abs(p.x) - 0.84 * tear) * 8.0) * 0.5 * edge_f;                // 两头的尖上常亮一道
	el += mix(p_blu, p_ice, 0.55) * sl * act * power;
	// ---------- 空间先裂出来的细纹 ----------
	if (crack > 0.001) {
		// 碎玻璃那样从中心往外裂：角向 × 对数半径去查裂纹图
		float rr = length(p * vec2(0.62, 1.05));
		vec2 pol = vec2(atan(p.y * 1.3, p.x) / 6.2831853 * 2.0, log(rr + 0.035) * 0.22);
		float ck = textureLod(nz_b, pol + seed, 0.0).b;
		float ck2 = textureLod(nz_b, pol * vec2(2.0, 2.2) + seed * 1.7, 0.0).b;
		rr += (e2 - 0.5) * 0.16;
		float front = crack * 0.52;
		float cw = smoothstep(0.42, 0.80, ck) + smoothstep(0.55, 0.85, ck2) * 0.5;
		float m = smoothstep(front, front - 0.16, rr) * smoothstep(0.0, 0.03, d0);
		el += mix(p_blu, p_ice, 0.5) * cw * m * 1.0;
		el += vec3(1.0) * cw * exp(-abs(rr - front) * 26.0) * smoothstep(0.0, 0.03, d0) * 1.1 * step(0.02, crack);
	}
	col += el;
	a = max(a, clamp(max(core * 0.8, blob) * act, 0.0, 1.0));
	ALBEDO = cb_tone(col) * edge_f;
	ALPHA = clamp(a, 0.0, 1.0) * edge_f;
}
