// 熔岩崩拳（上古传承 · 玄阶，2026-12-02）的贴地熔岩：一张平躺的面片（PlaneMesh 1×1，按 size_m 放大）。按 shape 画四样：
//   0 熔池（圆，边缘按噪声撕开）· 1 熔脉 / 熔河（长条，两头圆；reveal = 沿长度铺开到哪）· 2 熔岩脚印（小圆，MultiMesh 实例）· 3 预警圈（红光圈 + 放射裂纹）
// 熔池的样子（12-02 用户：「地上掉下的贴图也不好看」→ 第二版）：不再铺一整块不透明的熔岩贴图，而是「地裂开了、缝里透出熔岩」——
//   一张网状的发光裂缝（两层噪声的等值线：主缝粗亮、细缝淡）+ 缝之间一层很淡的暗赤烫痕 + 一圈细的亮边界（PvP 读得出范围）；
//   体积感靠池面往上窜的虚影火苗（rb_pool 的火团），不靠贴图。熔脉 / 熔河多一道沿长度的主裂缝。
//   age 0 → 1 = 冷却（缝变细变暗，最后淡掉）；boil 0 → 1 = 要喷发了（缝张开、整片烧亮、一圈圈往外翻的亮环）。
// 噪声查烘好的 cine_noise（R / B 四层分形、8 单位一周期；G 单层），不现算；不读屏幕。
// inst = true：MultiMesh 版，INSTANCE_CUSTOM x = 年纪 0 → 1、y = 种子、z = 透明度（脚印用）。
// 颜色 uniform 都是 source_color：网页兼容渲染器和桌面档一样。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_hot : source_color = vec4(1.0, 0.86, 0.5, 1.0);     // 亮芯
uniform vec4 col_lava : source_color = vec4(1.0, 0.42, 0.06, 1.0);   // 熔岩
uniform vec4 col_deep : source_color = vec4(0.55, 0.07, 0.02, 1.0);  // 暗熔
uniform vec4 col_crust : source_color = vec4(0.07, 0.05, 0.045, 1.0);  // 玄武岩壳
uniform vec4 col_ink : source_color = vec4(0.03, 0.01, 0.0, 1.0);    // 墨边
uniform int shape = 0;
uniform vec2 size_m = vec2(6.0, 6.0);     // 面片多大（米）：x 横、y 纵（长条 = 宽 × 长）
uniform float age = 0.0;
uniform float boil = 0.0;
uniform float alpha = 1.0;
uniform float seed = 0.0;
uniform float reveal = 1.0;               // 长出来：圆 = 半径比例；长条 = 沿长度铺到哪
uniform bool inst = false;

varying vec4 v_c;

void vertex() {
	v_c = inst ? INSTANCE_CUSTOM : vec4(age, seed, 1.0, 0.0);
}

float n_r(vec2 p) {
	return texture(noise_tex, p).r;
}

void fragment() {
	float ag = v_c.x;
	float sd = v_c.y;
	vec2 p = UV * 2.0 - 1.0;
	vec2 wp = p * size_m * 0.5;            // 面片上的米
	vec2 o = vec2(sd * 7.3, sd * 3.1);
	float t = TIME;
	float edge_n = n_r(wp * 0.11 + o) - 0.5;
	// ---- 形状：d < 1 在里面 ----
	float d;
	if (shape == 1) {
		float hx = size_m.x * 0.5;
		float hz = size_m.y * 0.5;
		// 沿长度铺开：只到 reveal（从 -hz 往 +hz 长）
		float lim = -hz + size_m.y * reveal;
		vec2 q = vec2(abs(wp.x), max(max(-hz + hx - wp.y, wp.y - (lim - hx)), 0.0));
		d = length(q) / hx + edge_n * 0.5;
	} else if (shape == 3) {
		d = length(p);
	} else {
		d = length(p) / max(reveal, 0.05) + edge_n * (shape == 2 ? 0.55 : 0.42);
	}
	if (shape == 3) {
		// 预警圈：一道往里收的红光圈 + 放射的裂纹 + 中间一层暗红（boil 越大越亮）
		float ring = 1.0 - smoothstep(0.0, 0.06, abs(d - 0.93));
		float ang = atan(p.y, p.x);
		float rays = pow(abs(sin(ang * 5.0 + n_r(vec2(ang * 0.3, 0.2) + o) * 4.0)), 18.0) * smoothstep(0.15, 0.9, d) * (1.0 - smoothstep(0.9, 1.0, d));
		float fill = (1.0 - smoothstep(0.85, 1.0, d)) * (0.18 + 0.3 * boil);
		vec3 c = mix(col_deep.rgb, col_lava.rgb, clamp(ring + rays, 0.0, 1.0));
		c = mix(c, col_hot.rgb, ring * boil);
		float a = max(max(ring, rays * 0.9), fill) * (0.55 + 0.45 * sin(t * 18.0) * boil + 0.45 * boil);
		ALBEDO = c;
		ALPHA = clamp(a * alpha * v_c.z, 0.0, 1.0);
	} else if (shape == 2) {
		// 脚印：只有半米多，噪声在这么小的面上几乎不变 —— 单独画：亮芯 → 熔岩 → 暗熔的径向渐变，年纪越大黑壳从边上往里结，最后淡掉
		if (d > 1.0) {
			discard;
		}
		float nf = n_r(wp * 0.9 + o);
		vec3 c2 = mix(col_hot.rgb, col_lava.rgb, smoothstep(0.0, 0.55, d));
		c2 = mix(c2, col_deep.rgb, smoothstep(0.45, 0.85, d));
		float cool = smoothstep(0.25, 0.95, ag + (1.0 - d) * -0.35 + (nf - 0.5) * 0.4);
		c2 = mix(c2, col_crust.rgb * (0.8 + 0.5 * nf), cool);
		c2 = mix(c2, col_ink.rgb, smoothstep(0.86, 0.97, d));
		ALBEDO = c2;
		ALPHA = clamp((1.0 - smoothstep(0.97, 1.0, d)) * (1.0 - smoothstep(0.7, 1.0, ag)) * alpha * v_c.z, 0.0, 1.0);
	} else {
		if (d > 1.0) {
			discard;
		}
		// ---- 熔痕：网状发光裂缝 ----
		float heat = 1.0 - ag * 0.85;
		float flow = t * (0.03 + 0.12 * boil);
		float n1 = n_r(wp * 0.13 + o + vec2(flow, flow * 0.5));
		float n2 = texture(noise_tex, wp * 0.3 - o.yx + vec2(-flow, flow)).b;
		float wide = 0.03 + 0.05 * boil + 0.015 * (1.0 - ag);
		float c1 = 1.0 - smoothstep(0.0, wide, abs(n1 - 0.5));
		float c2 = (1.0 - smoothstep(0.0, wide * 0.6, abs(n2 - 0.5))) * 0.75;
		float core = 0.0;
		if (shape == 1) {
			// 熔脉：沿长度一道主裂缝（左右歪一点），两边是网状细缝
			float wob = (n_r(vec2(wp.y * 0.08, 0.37) + o) - 0.5) * size_m.x * 0.35;
			core = 1.0 - smoothstep(0.0, 0.18 + 0.25 * boil, abs(wp.x - wob));
		}
		float crack = clamp(max(max(c1, c2), core), 0.0, 1.0) * heat;
		float inside = 1.0 - smoothstep(0.7, 1.0, d);
		// 缝：暗熔 → 熔岩 → 亮芯（越粗越亮）；缝两边一道暗赤烧痕（白格子地上靠它读出裂缝）
		vec3 c = mix(col_deep.rgb, col_lava.rgb, smoothstep(0.2, 0.7, crack));
		c = mix(c, col_hot.rgb, smoothstep(0.65, 1.0, crack) * (0.6 + 0.4 * boil));
		float burn = (1.0 - smoothstep(0.0, wide * 3.0, abs(n1 - 0.5))) * (1.0 - c1) * inside;
		c = mix(c, col_ink.rgb, burn * 0.6);
		// 底：一层很淡的暗赤（越往中心越热）
		float base = (0.12 + 0.18 * (1.0 - d)) * heat * inside + 0.35 * boil * inside;
		// 边界：一圈细的亮线 + 外侧一点暗
		float ring = (1.0 - smoothstep(0.0, 0.035, abs(d - 0.93))) * heat;
		c = mix(c, col_lava.rgb, ring * (1.0 - crack));
		// 要喷了：一圈圈往外翻的亮环
		float rings = pow(0.5 + 0.5 * sin(d * 22.0 - t * 20.0), 6.0) * boil * inside;
		c = mix(c, col_hot.rgb, rings * 0.8);
		float a = max(max(crack * (0.55 + 0.45 * inside), base), max(ring * 0.75, burn * 0.45));
		a = max(a, rings * 0.7);
		float fade = 1.0 - smoothstep(0.75, 1.0, ag);
		ALBEDO = c;
		ALPHA = clamp(a * fade * alpha * v_c.z, 0.0, 1.0);
	}
}
