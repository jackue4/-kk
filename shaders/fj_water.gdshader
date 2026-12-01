shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
// 法诀 · 试诀台的水面（2026-12-01，scripts/fajue/fj_stage.gd）。和启灵星界的水面（draw_water.gdshader）一个调子：
// 平静的深靛水面，带一点折射 / 倒影的质感 —— 倒影 = 镜像相机拍的小图，按水纹法线挪一点再取；水下一张淡淡的经纬格（顺便当距离的刻度）。
// 和启灵那张不一样的地方：试诀台搭在主场景里很远的地方（不在世界原点），所以水纹 / 阵盘 / 涟漪全按「台子自己的坐标」算
//   （水面网格就挂在台子原点，顶点的模型坐标 = 台子坐标）；阵盘不在原点（在小人脚下，ring_at）；没有品阶染色那一套。
// 颜色按屏幕色写，出口处桌面渲染器再转线性（兼容渲染器把 ALBEDO 当 sRGB：不转）。

uniform sampler2D refl_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ring_tex : filter_linear_mipmap, repeat_disable;
uniform float t = 0.0;
uniform vec4 rip[8];                             // 涟漪：xz（台子坐标）、起始时刻、强度
uniform int rip_n = 8;
uniform vec3 hor_col = vec3(0.3, 0.31, 0.48);    // 地平线雾色（天穹那边用同一个）
uniform vec3 ring_col = vec3(0.62, 0.72, 1.0);
uniform float ring_k = 0.4;
uniform float ring_rot = 0.0;
uniform float ring_r = 2.0;
uniform vec2 ring_at = vec2(0.0);                // 阵盘在哪（小人脚下）
uniform float refl_k = 0.85;                     // 倒影多亮（法术的光映在水里，压一点别过曝）
uniform float calm = 1.0;
uniform float fog_k = 0.0105;                    // 远处多快淡进地平线的雾（镜头拉高拉远以后要调小：不然整片水面都泡在雾里）
uniform float grid_far = 0.03;                   // 浮在水面上的经纬格多快淡没

varying vec3 v_lp;
varying vec3 v_tv;

void vertex() {
	v_lp = VERTEX;
	v_tv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
}

vec3 to_out(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

vec2 rot2(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

void fragment() {
	vec2 p = v_lp.xz;
	float dist = length(v_tv);
	vec3 vd = v_tv / max(dist, 0.001);
	// ---- 水纹法线（xz）：两层慢慢流的噪声 ----
	vec2 g1 = vec2(texture(noise_tex, p * 0.031 + vec2(t * 0.006, t * 0.004)).r, texture(noise_tex, p * 0.031 + vec2(0.37 - t * 0.005, 0.11 + t * 0.007)).b) - 0.5;
	vec2 g2 = vec2(texture(noise_tex, p * 0.12 + vec2(-t * 0.011, t * 0.008)).b, texture(noise_tex, p * 0.12 + vec2(0.61 + t * 0.009, 0.27 - t * 0.012)).r) - 0.5;
	vec2 n = (g1 * 0.9 + g2 * 0.45) * calm;
	float crest = 0.0;
	vec2 rp = p - ring_at;
	float pl = length(rp) + 0.001;
	n += rp / pl * sin(pl * 4.6 - t * 2.2) * exp(-pl * 0.6) * 0.12;      // 小人脚下一圈圈细纹
	for (int i = 0; i < 8; i++) {
		if (i >= rip_n) {
			break;
		}
		vec4 r = rip[i];
		float age = t - r.z;
		if (r.w > 0.0 && age > 0.0 && age < 4.5) {
			vec2 dv = p - r.xy;
			float dd = length(dv) + 0.001;
			float w = 0.34 + age * 0.3;
			float x = (dd - age * 3.3) / w;
			float wave = sin(x * 3.6) * exp(-x * x * 0.7) * r.w * exp(-age * 1.05) / (1.0 + dd * 0.1);
			n += dv / dd * wave;
			crest += max(wave, 0.0);
		}
	}
	// ---- 倒影：镜像相机的图（上下颠倒取），按水纹挪；越远挪得越少 ----
	float att = 1.0 / (1.0 + dist * 0.07);
	vec2 ruv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + n * vec2(0.03, 0.055) * att;
	vec3 refl = texture(refl_tex, clamp(ruv, vec2(0.002), vec2(0.998))).rgb * refl_k;
	// ---- 水下：深靛 + 经纬格 ----
	vec3 under = vec3(0.02, 0.026, 0.066);
	vec2 gp = (p + n * 0.3) / 2.5;
	vec2 gf = abs(fract(gp) - 0.5);
	vec2 fw = fwidth(gp);
	vec2 ln = smoothstep(0.5 - fw * 1.5, vec2(0.5), gf);
	float grid = max(ln.x, ln.y) * clamp(1.0 - max(fw.x, fw.y) * 3.5, 0.0, 1.0);
	under += vec3(0.42, 0.48, 0.82) * grid * 0.1;
	float cosv = clamp(-vd.y, 0.0, 1.0);
	float fres = mix(0.4, 1.0, pow(1.0 - cosv, 2.4));
	vec3 col = mix(under, refl, fres);
	// ---- 阵盘（小人脚下，慢慢转；自己发光，不被倒影盖住）----
	if (ring_k > 0.002 && pl < ring_r * 1.1) {
		vec2 rq = rp + n * 0.4;
		vec2 u1 = rot2(rq, ring_rot) / (ring_r * 2.0) + 0.5;
		vec2 u2 = rot2(rq, -ring_rot * 1.7 + 0.6) / (ring_r * 1.28) + 0.5;
		float ra = texture(ring_tex, clamp(u1, vec2(0.0), vec2(1.0))).a;
		float rb = texture(ring_tex, clamp(u2, vec2(0.0), vec2(1.0))).a * step(abs(u2.x - 0.5), 0.5) * step(abs(u2.y - 0.5), 0.5);
		col += ring_col * (ra + rb * 0.6) * ring_k;
		col += ring_col * exp(-pl * pl * 0.9) * ring_k * 0.14;
	}
	col += vec3(0.5, 0.56, 0.9) * grid * 0.2 * exp(-dist * grid_far);      // 经纬格也浮一点在水面上（不然被倒影盖没了）
	col += hor_col * crest * 0.3;
	// ---- 远处淡进雾里 ----
	float fogk = 1.0 - exp(-dist * fog_k);
	col = mix(col, hor_col, fogk);
	ALBEDO = to_out(col);
}
