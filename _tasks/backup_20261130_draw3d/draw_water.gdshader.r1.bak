shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
// 启灵 · 星界的水面（2026-11-30，scripts/inherit/draw_stage.gd；一张很大的水平面，y = 0）。
// 用户：「地面是一片平静的水面，有一点折射的质感」。
// 倒影 = 另一只镜像相机拍的小图（refl_tex：天、卡、光柱、主角都在里面），按水波法线挪一点再取 → 倒影跟着水纹晃；
// 水下 = 深靛底 + 一张淡淡的经纬格（跟着水纹折一下）+ 主角脚下的阵盘（也折）；远处淡进地平线的雾。
// 水纹 = 两层慢慢流的噪声（查贴图）+ 主角脚下一圈圈细纹 + 最多 8 个落点的涟漪（rip：xz、起始时刻、强度）。
// 颜色按屏幕色写，出口处桌面渲染器再转线性（见 draw_sky.gdshader）。

uniform sampler2D refl_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ring_tex : filter_linear_mipmap, repeat_disable;
uniform float t = 0.0;
uniform vec4 rip[8];
uniform int rip_n = 8;
uniform vec3 hor_col = vec3(0.72, 0.73, 0.9);
uniform vec3 tint = vec3(1.0);
uniform float tint_k = 0.0;
uniform float dim_k = 0.0;
uniform vec3 ring_col = vec3(0.7, 0.8, 1.0);
uniform float ring_k = 0.5;
uniform float ring_rot = 0.0;
uniform float ring_r = 3.4;
uniform vec3 glow_col = vec3(1.0, 0.8, 0.4);     // 水面中心一片光（神阶：水被照成金的）
uniform float glow_k = 0.0;
uniform vec2 glow_at = vec2(0.0);
uniform float calm = 1.0;                        // 水纹大小（蓄力时乱一点）

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	vec2 p = v_wp.xz;
	vec3 tv = v_wp - CAMERA_POSITION_WORLD;
	float dist = length(tv);
	vec3 vd = tv / max(dist, 0.001);
	// ---- 水纹法线（xz）----
	vec2 g1 = vec2(texture(noise_tex, p * 0.031 + vec2(t * 0.006, t * 0.004)).r, texture(noise_tex, p * 0.031 + vec2(0.37 - t * 0.005, 0.11 + t * 0.007)).b) - 0.5;
	vec2 g2 = vec2(texture(noise_tex, p * 0.12 + vec2(-t * 0.011, t * 0.008)).b, texture(noise_tex, p * 0.12 + vec2(0.61 + t * 0.009, 0.27 - t * 0.012)).r) - 0.5;
	vec2 n = (g1 * 0.9 + g2 * 0.45) * calm;
	float crest = 0.0;
	float pl = length(p) + 0.001;
	n += p / pl * sin(pl * 4.6 - t * 2.2) * exp(-pl * 0.5) * 0.14;       // 主角脚下一圈圈细纹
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
	vec3 refl = texture(refl_tex, clamp(ruv, vec2(0.002), vec2(0.998))).rgb;
	// ---- 水下：深靛 + 经纬格 + 阵盘 ----
	vec3 hc = mix(hor_col, hor_col * tint * 1.25, tint_k * 0.4);
	vec3 under = vec3(0.02, 0.026, 0.066);
	vec2 gp = (p + n * 0.3) / 2.5;
	vec2 gf = abs(fract(gp) - 0.5);
	vec2 fw = fwidth(gp);
	vec2 ln = smoothstep(0.5 - fw * 1.5, vec2(0.5), gf);
	float grid = max(ln.x, ln.y) * clamp(1.0 - max(fw.x, fw.y) * 3.5, 0.0, 1.0);
	under += vec3(0.42, 0.48, 0.82) * grid * 0.1;
	under = mix(under, under * tint * 1.3, tint_k * 0.2);
	under *= 1.0 - dim_k * 0.6;
	float cosv = clamp(-vd.y, 0.0, 1.0);
	float fres = mix(0.4, 1.0, pow(1.0 - cosv, 2.4));
	vec3 col = mix(under, refl, fres);
	// ---- 阵盘（主角脚下，慢慢转；自己发光，不被倒影盖住）----
	if (ring_k > 0.002 && pl < ring_r * 1.1) {
		vec2 rq = p + n * 0.4;
		vec2 u1 = rot2(rq, ring_rot) / (ring_r * 2.0) + 0.5;
		vec2 u2 = rot2(rq, -ring_rot * 1.7 + 0.6) / (ring_r * 1.28) + 0.5;
		float ra = texture(ring_tex, clamp(u1, vec2(0.0), vec2(1.0))).a;
		float rb = texture(ring_tex, clamp(u2, vec2(0.0), vec2(1.0))).a * step(abs(u2.x - 0.5), 0.5) * step(abs(u2.y - 0.5), 0.5);
		col += ring_col * (ra + rb * 0.6) * ring_k;
		col += ring_col * exp(-pl * pl * 0.5) * ring_k * 0.16;
	}
	if (glow_k > 0.002) {
		float gd = length(p - glow_at);
		col += glow_col * (exp(-gd * gd * 0.02) * 0.5 + exp(-gd * 0.06) * 0.22) * glow_k * (0.75 + 0.5 * (g2.x + 0.5));
	}
	col += vec3(0.5, 0.56, 0.9) * grid * 0.2 * exp(-dist * 0.03);      // 经纬格也浮一点在水面上（不然被倒影盖没了）
	col += hc * crest * 0.3;
	// ---- 远处淡进雾里 ----
	float fogk = 1.0 - exp(-dist * 0.0105);
	col = mix(col, hc * (1.0 - dim_k * 0.6), fogk);
	ALBEDO = to_out(col);
}
