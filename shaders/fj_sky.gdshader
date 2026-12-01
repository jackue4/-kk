shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
// 法诀 · 试诀台的天穹（2026-12-01 重写，scripts/fajue/fj_stage.gd；一只跟着镜头走的大球，从里面看）。
// 启灵星界那片天（draw_sky.gdshader）的精简版：竖向渐变（天顶深靛 → 蓝紫 → 地平线一线淡雾）+ 两层星 + 一道银河 + 一抹星云；
// 异象那些（涡旋 / 极光 / 雷云 / 天门）都不要 —— 这儿的主角是法术，天只当底。
// 和启灵那张不一样的一处：试诀台的镜头在人身后往下看，画面里只露出地平线往上十来度的一截天；照原样画，这一截全是地平线的雾，星和银河都在画外。
//   所以先把方向「往上提」（lift：仰角的正切乘几倍）再画 —— 等于把整片天压扁了贴到地平线上，星、银河、渐变都落进这一截里。
// 颜色按屏幕色（sRGB）写、按屏幕色运算，出口处桌面渲染器再转线性（兼容渲染器把 ALBEDO 当 sRGB：不转）。
// 噪声一律查 fx/cine/cine_noise.png（手机档铺满屏，别现算噪声）。

uniform sampler2D star_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
uniform float lift = 2.4;                       // 把天往地平线压多少
uniform vec3 mw_n = vec3(0.0, 1.0, 0.0);        // 银河所在大圆的法线（都是提过以后的方向）
uniform vec3 mw_a = vec3(1.0, 0.0, 0.0);        // 银河面里的两根轴
uniform vec3 mw_b = vec3(0.0, 0.0, 1.0);
uniform float mw_k = 1.0;                       // 银河浓淡
uniform vec3 neb_dir = vec3(0.7, 0.45, -0.55);  // 星云在哪
uniform float neb_k = 0.6;
uniform vec3 hor_col = vec3(0.3, 0.31, 0.48);   // 地平线雾色（水面远处也淡成它）
uniform float night = 0.7;                      // 0 = 薄暮（地平线一带亮着）/ 1 = 夜
uniform float mist_k = 11.0;                    // 地平线那道雾收得多快

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
}

vec3 to_out(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

// 两层星：小星（密一点、细）+ 大星（稀、带芒）。d = 方向（上半球）
float stars(vec3 d, float tw_t) {
	vec2 uv = d.xz / (1.0 + abs(d.y));
	vec3 s1 = texture(star_tex, uv * 2.6 + vec2(0.13, 0.41)).rgb;
	vec3 s2 = texture(star_tex, vec2(uv.y, -uv.x) * 4.3 + vec2(0.57, 0.22)).rgb;
	float tw1 = 0.72 + 0.28 * sin(tw_t * (1.2 + s1.g * 2.6) + s1.g * 43.0);
	float tw2 = 0.7 + 0.3 * sin(tw_t * (1.6 + s2.g * 2.2) + s2.g * 31.0);
	return s1.r * tw1 * 1.25 + s1.b * (0.85 + 0.15 * tw1) * 1.5 + s2.r * tw2 * 0.55;
}

void fragment() {
	vec3 d0 = normalize(v_dir);
	if (d0.y < 0.0) {
		ALBEDO = to_out(hor_col);
	} else {
		vec3 d = normalize(vec3(d0.x, d0.y * lift, d0.z));
		float h = d.y;
		float a = clamp(h, 0.0, 1.0);
		// ---- 底色：天顶深靛 → 蓝紫 → 地平线的雾 ----
		vec3 zen = vec3(0.028, 0.032, 0.085);
		vec3 mid = mix(vec3(0.115, 0.125, 0.27), vec3(0.05, 0.056, 0.14), night);
		vec3 col = mix(mid, zen, smoothstep(0.05, 0.7, a));
		float mist = exp(-a * mist_k);
		float mist2 = exp(-a * mist_k * 0.4);
		col = mix(col, mix(vec3(0.3, 0.31, 0.52), vec3(0.085, 0.095, 0.22), night), mist2 * 0.5);
		float sv = stars(d, t);
		float star_fade = (1.0 - mist) * smoothstep(0.0, 0.08, h);
		// ---- 银河：沿大圆的一道光带 ----
		float mv = dot(d, mw_n);
		float mu = atan(dot(d, mw_b), dot(d, mw_a)) / TAU;
		float n1 = texture(noise_tex, vec2(mu * 2.0, mv * 0.9 + 0.31)).r;
		float n2 = texture(noise_tex, vec2(mu * 5.0 + 0.4, mv * 2.6 + 0.07)).b;
		float wide = exp(-mv * mv * 13.0);
		float core = exp(-mv * mv * 70.0);
		float lanes = smoothstep(0.42, 0.72, n2) * core;
		float dens = (wide * (0.25 + 0.9 * n1) + core * (0.3 + 0.7 * n2)) * (1.0 - lanes * 0.75);
		dens *= mw_k * (1.0 - mist) * smoothstep(-0.02, 0.12, h);
		vec3 mwc = mix(vec3(0.2, 0.25, 0.5), vec3(0.62, 0.58, 0.82), clamp(core * (0.4 + n2), 0.0, 1.0));
		col += mwc * dens * 0.5;
		sv *= 1.0 + dens * 1.6;                     // 银河里的星更密更亮
		// ---- 星云：一抹深蓝的絮 ----
		float nd = dot(d, neb_dir);
		if (nd > 0.55 && neb_k > 0.002) {
			vec2 np = (d - neb_dir * nd).xy * 2.2;
			float nn = texture(noise_tex, np * 0.5 + vec2(0.2, t * 0.002)).r;
			float nn2 = texture(noise_tex, np * 1.3 + vec2(0.7, 0.3) + nn * 0.2).b;
			float patch_k = smoothstep(0.55, 0.92, nd) * neb_k;
			float wisp = smoothstep(0.38, 0.8, nn * 0.65 + nn2 * 0.5) * patch_k;
			col = mix(col, col * 0.55, wisp * 0.5);                                  // 絮心压暗
			float rim = smoothstep(0.3, 0.5, nn * 0.65 + nn2 * 0.5) * (1.0 - wisp) * patch_k;
			col += vec3(0.14, 0.2, 0.55) * rim * 0.55 * (1.0 - mist);
		}
		col += vec3(0.86, 0.9, 1.0) * sv * star_fade * (1.0 + 0.45 * night);
		// ---- 地平线的雾（盖在星和银河上）----
		col = mix(col, hor_col, mist * mix(0.94, 0.82, night));
		ALBEDO = to_out(col);
	}
}
