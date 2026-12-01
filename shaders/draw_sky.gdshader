shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
// （别加 depth_draw_never：不写深度的材质会被排进透明那一趟，天穹就盖在卡背后的光晕 / 光柱上面了）
// 启灵 · 星界的天穹（2026-11-30，scripts/inherit/draw_stage.gd；一只跟着镜头走的大球，从里面看）。
// 用户：「简约繁星加一点银河」+「根据可能出现的卡片，天空有对应的异象表现」。
// 层次（从底到顶）：竖向渐变（天顶深靛 → 中段蓝紫 → 地平线一带淡紫白的雾）→ 星（两层星点图，各自闪）→ 一道银河（沿大圆的光带 + 尘埃暗条）
//   → 右上一抹星云 → 异象：天穹涡旋（星被卷着转、旋臂、一圈光环、天眼）/ 极光帘（灵青、玄蓝）/ 雷云（天紫）/ 天门裂隙（神金）。
// 颜色全按屏幕色（sRGB）写、按屏幕色运算，出口处桌面渲染器再转线性（兼容渲染器把 ALBEDO 当 sRGB：不转）。
// 噪声一律查 fx/cine/cine_noise.png（R / B 平滑 fbm，可平铺）；手机档铺满屏，别现算噪声。

uniform sampler2D star_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
uniform vec3 mw_n = vec3(0.0, 1.0, 0.0);        // 银河所在大圆的法线
uniform vec3 mw_a = vec3(1.0, 0.0, 0.0);        // 银河面里的两根轴（沿带方向的角度用）
uniform vec3 mw_b = vec3(0.0, 0.0, 1.0);
uniform float mw_k = 1.0;                       // 银河浓淡
uniform vec3 neb_dir = vec3(0.7, 0.45, -0.55);  // 星云在哪
uniform vec3 omen_dir = vec3(0.0, 0.45, -0.89); // 异象在天上哪个方向
uniform vec3 omen_x = vec3(1.0, 0.0, 0.0);      // 异象切面的两根轴
uniform vec3 omen_y = vec3(0.0, 0.89, 0.45);
uniform float omen_k = 0.0;                     // 涡旋开了多少
uniform float omen_spin = 0.0;                  // 涡旋转过的角（弧度，脚本累加）
uniform vec3 omen_col = vec3(0.85, 0.9, 1.0);   // 异象的颜色（屏幕色）
uniform float storm_k = 0.0;                    // 雷云（天阶起）
uniform float bolt_k = 0.0;                     // 打雷那一下：云被照亮
uniform float rift_k = 0.0;                     // 天门裂开多少（神阶）
uniform float aurora_k = 0.0;                   // 极光帘
uniform vec3 aurora_a = vec3(0.2, 1.0, 0.6);    // 极光下沿 / 上沿的颜色
uniform vec3 aurora_b = vec3(0.3, 0.6, 1.0);
uniform vec3 hor_col = vec3(0.72, 0.73, 0.9);   // 地平线雾色（水面远处也淡成它）
uniform float dim_k = 0.0;                      // 整片天压暗（神阶定格时）
uniform vec3 tint = vec3(1.0);                  // 整片天染一点品阶色
uniform float tint_k = 0.0;
uniform float night = 0.0;                      // 0 = 待机的薄暮（地平线一带亮着）/ 1 = 演出时天色暗下来（卡和异象才跳得出来）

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

vec3 rot_axis(vec3 v, vec3 k, float a) {
	float ca = cos(a);
	float sa = sin(a);
	return v * ca + cross(k, v) * sa + k * dot(k, v) * (1.0 - ca);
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
	vec3 d = normalize(v_dir);
	float h = d.y;
	float a = clamp(h, 0.0, 1.0);
	// ---- 底色：天顶深靛 → 蓝紫 → 地平线的雾 ----
	vec3 zen = vec3(0.028, 0.032, 0.085);
	vec3 mid = mix(vec3(0.115, 0.125, 0.27), vec3(0.05, 0.056, 0.14), night);
	vec3 col = mix(mid, zen, smoothstep(0.05, 0.7, a));
	float mist = exp(-a * 8.5);
	float mist2 = exp(-a * 3.2);
	col = mix(col, mix(vec3(0.3, 0.31, 0.52), vec3(0.085, 0.095, 0.22), night), mist2 * 0.5);
	// ---- 异象的切面坐标（星要跟着涡旋转，先算）----
	float od = dot(d, omen_dir);
	vec2 op = vec2(dot(d, omen_x), dot(d, omen_y)) / max(od, 0.08);
	float orr = length(op) + step(od, 0.0) * 9.0;
	float oang = atan(op.y, op.x);
	// ---- 星：涡旋开了以后被卷着转（越近转得越多），拖出一点弧 ----
	vec3 sd = d;
	float sv = 0.0;
	float star_fade = (1.0 - mist) * smoothstep(0.0, 0.1, h);
	if (omen_k > 0.002) {
		float fall = exp(-orr * 2.2) * omen_k;
		float ang = omen_spin * fall;
		float smear = 0.07 * fall * min(omen_k * 2.0, 1.0);
		sd = rot_axis(d, omen_dir, ang);
		sv = stars(sd, t) * 0.55;
		sv += stars(rot_axis(d, omen_dir, ang - smear), t) * 0.3;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		sv += stars(rot_axis(d, omen_dir, ang - smear * 2.0), t) * 0.22;
#else
		sv *= 1.2;
#endif
		sv *= 1.0 + fall * 0.5;
	} else {
		sv = stars(d, t);
	}
	// ---- 银河：沿大圆的一道光带 ----
	float mv = dot(d, mw_n);
	float mu = atan(dot(d, mw_b), dot(d, mw_a)) / TAU;
	float n1 = texture(noise_tex, vec2(mu * 2.0, mv * 0.9 + 0.31)).r;
	float n2 = texture(noise_tex, vec2(mu * 5.0 + 0.4, mv * 2.6 + 0.07)).b;
	float wide = exp(-mv * mv * 13.0);
	float core = exp(-mv * mv * 70.0);
	float lanes = smoothstep(0.42, 0.72, n2) * core;
	float dens = (wide * (0.25 + 0.9 * n1) + core * (0.3 + 0.7 * n2)) * (1.0 - lanes * 0.75);
	dens *= mw_k * (1.0 - mist) * smoothstep(-0.02, 0.16, h);
	vec3 mwc = mix(vec3(0.2, 0.25, 0.5), vec3(0.62, 0.58, 0.82), clamp(core * (0.4 + n2), 0.0, 1.0));
	col += mwc * dens * 0.5;
	sv *= 1.0 + dens * 1.6;                     // 银河里的星更密更亮
	// ---- 星云：一抹深蓝的絮 ----
	float nd = dot(d, neb_dir);
	if (nd > 0.55) {
		vec2 np = (d - neb_dir * nd).xy * 2.2;
		float nn = texture(noise_tex, np * 0.5 + vec2(0.2, t * 0.002)).r;
		float nn2 = texture(noise_tex, np * 1.3 + vec2(0.7, 0.3) + nn * 0.2).b;
		float patch_k = smoothstep(0.55, 0.92, nd);
		float wisp = smoothstep(0.38, 0.8, nn * 0.65 + nn2 * 0.5) * patch_k;
		col = mix(col, col * 0.55, wisp * 0.5);                                  // 絮心压暗
		float rim = smoothstep(0.3, 0.5, nn * 0.65 + nn2 * 0.5) * (1.0 - wisp) * patch_k;
		col += vec3(0.14, 0.2, 0.55) * rim * 0.55 * (1.0 - mist);
	}
	col += vec3(0.86, 0.9, 1.0) * sv * star_fade * (1.0 + 0.45 * night);
	// ---- 极光帘（灵 / 玄）：从异象那边垂下来 ----
	if (aurora_k > 0.002) {
		float az = atan(d.x, -d.z);
		float wv = texture(noise_tex, vec2(az * 0.11 + t * 0.006, 0.23)).r;
		float h0 = 0.11 + 0.2 * wv;
		float rays = texture(noise_tex, vec2(az * 0.8 + wv * 0.35, t * 0.012)).b;
		float fine = texture(noise_tex, vec2(az * 3.1 + t * 0.01, h * 0.25 + 0.5)).r;
		float prof = smoothstep(h0 - 0.03, h0 + 0.015, h) * exp(-max(h - h0, 0.0) * 4.6);
		float au = prof * (0.25 + 1.1 * smoothstep(0.3, 0.75, rays)) * (0.55 + 0.75 * fine);
		au *= aurora_k * smoothstep(2.1, 0.5, abs(az));
		col += mix(aurora_a, aurora_b, clamp((h - h0) * 3.2, 0.0, 1.0)) * au * 0.5;
	}
	// ---- 异象：一圈细细的天环（环里是更深的天）+ 环外卷着的光丝；天阶起四周压下来雷云；神阶环心裂开一道天门 ----
	if (omen_k > 0.002 && od > 0.0) {
		float k = min(omen_k, 1.0);
		float r0 = 0.13 * (0.5 + 0.5 * k);
		float arm_n = texture(noise_tex, vec2(oang / TAU + orr * 0.9 - omen_spin * 0.05, orr * 1.4 - t * 0.02)).r;
		float arm_f = texture(noise_tex, vec2(oang / TAU * 2.0 - orr * 1.8 + omen_spin * 0.03, orr * 3.0 + 0.5)).b;
		if (storm_k > 0.002) {
			// 雷云：暗的、厚的，朝着天环的那一边镶一道品阶色的边；打雷时整团被照亮
			float cl = smoothstep(0.3, 0.68, arm_n * 0.75 + arm_f * 0.45) * smoothstep(1.5, 0.15, orr) * smoothstep(r0 * 0.7, r0 * 2.0, orr) * storm_k;
			vec3 cloud_c = mix(vec3(0.028, 0.024, 0.06), omen_col * 0.14, 0.25 + 0.4 * arm_f);
			col = mix(col, cloud_c, cl * 0.9);
			col += omen_col * cl * (1.0 - cl) * 1.1 * exp(-orr * 2.4);
			col += omen_col * cl * bolt_k * (0.35 + 0.8 * arm_f);
			col += mix(omen_col, vec3(1.0), 0.5) * bolt_k * exp(-orr * 1.8) * 0.3;
		}
		float inside = smoothstep(r0, r0 * 0.72, orr);
		col = mix(col, col * 0.3, inside * 0.75 * k);
		float x = (orr - r0) / 0.011;
		float ring = exp(-x * x) * (0.7 + 0.55 * arm_f);
		float glow = exp(-abs(orr - r0) * 24.0);
		float wisps = smoothstep(0.42, 0.8, arm_n * 0.7 + arm_f * 0.45) * exp(-max(orr - r0, 0.0) * 5.0) * step(r0, orr);
		float x2 = (orr - r0 * 2.0) / 0.007;
		float ring2 = exp(-x2 * x2) * arm_n * 0.3;
		col += omen_col * (ring * 0.95 + glow * 0.32 + wisps * 0.3 + ring2) * k;
		col += mix(omen_col, vec3(1.0), 0.5) * (ring + glow * 0.4) * max(omen_k - 1.0, 0.0) * 1.6;      // 升阶那一下：天环猛亮
		if (rift_k > 0.002) {
			// 天门：竖着穿过天环的一道裂隙，里面是金白的光，四周一丝丝放射
			float hw = 0.006 + 0.034 * rift_k;
			float hh = r0 * (1.2 + 1.9 * rift_k);
			float yy = clamp(op.y / hh, -1.0, 1.0);
			float lens = hw * (1.0 - yy * yy) + (arm_f - 0.5) * 0.012 * rift_k;
			float dl = abs(op.x) - lens;
			float in_r = smoothstep(0.006, -0.002, dl) * step(abs(op.y), hh);
			float rg = exp(-max(dl, 0.0) * 30.0) * smoothstep(hh * 1.4, hh * 0.3, abs(op.y));
			float beams = pow(texture(noise_tex, vec2(oang / TAU * 3.0, 0.3 + t * 0.01)).r, 2.6) * exp(-orr * 2.2);
			col += vec3(1.0, 0.72, 0.28) * (rg * 0.9 + beams * 0.9) * rift_k;
			col = mix(col, vec3(1.0, 0.95, 0.78), in_r * min(rift_k * 1.5, 1.0));
		}
	}
	// ---- 地平线的雾（盖在星和银河上）----
	vec3 hc = mix(hor_col, hor_col * tint * 1.25, tint_k * 0.4);
	col = mix(col, hc, mist * mix(0.94, 0.82, night));
	col = mix(col, col * tint * 1.3, tint_k * 0.2);
	col *= 1.0 - dim_k * 0.6;
	if (h < 0.0) {
		col = hc * (1.0 - dim_k * 0.6);
	}
	ALBEDO = to_out(col);
}
