// 踏云步（2026-12-02 第二版：动漫渲染；用户「踏云步的特效不好看，参考飞瀑的水特效，多利用动画风的渲染去做」）的云。照飞瀑那套做法：
//   · 实心、不半透明：alpha 只有 0 / 1（ALPHA_SCISSOR，走不透明队列），消散是一块块硬边剥落，不是淡出
//   · 硬色阶赛璐璐：亮面白 → 云身淡紫白 → 背光长春花蓝，三档之间没有渐变；迎光那一侧的轮廓一道晨光金边（动画里夕照的积云）
//   · 墨线：云团（mode 0）靠 next_pass 的外扩描边；云带 / 云环（mode 1 / 2）在着色器里画最外一圈藏青墨边
//   · 云带 / 云环的两边是一个个鼓起来的云头（扇贝边），中间顺着走向几道断断续续往前流的速度线；散的时候从尾巴一截截剥掉
// mode 0 = 云团（球 / 积云 / 祥云纹，光照用视角空间里固定的一盏左上光：屏幕上永远是左上亮、右下暗，同动画）
// mode 1 = 云带（带子，UV.x 0 尾 → 1 头，UV.y 横跨；len_m = 带子长多少米，扇贝 / 速度线按米算）
// mode 2 = 云环（UV.x 绕一圈 0 → 1，len_m = 周长）
// 颜色都是 source_color（网页兼容渲染器一样）；不读屏幕、不采贴图（手机档也能铺大面）。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform vec4 col_hi : source_color = vec4(1.0, 1.0, 1.0, 1.0);        // 亮面
uniform vec4 col_mid : source_color = vec4(0.86, 0.88, 0.98, 1.0);    // 云身
uniform vec4 col_lo : source_color = vec4(0.5, 0.56, 0.86, 1.0);      // 背光（长春花蓝）
uniform vec4 col_rim : source_color = vec4(1.0, 0.72, 0.3, 1.0);      // 晨光金边
uniform vec4 col_ink : source_color = vec4(0.16, 0.18, 0.4, 1.0);     // 藏青墨线
uniform float mode = 0.0;
uniform float age = 0.0;          // 云带 / 云环：0 → 1 从尾巴一截截剥掉
uniform float fade = 1.0;         // 1 完整 → 0 一块块没掉（云团 / 云带都认）
uniform float glow = 0.0;         // 鼓亮一下（整体往金色提）
uniform float lit = 0.0;          // 整块染成金（祥云纹上亮起的云势）
uniform float rim_k = 1.0;        // 金边多宽
uniform float seed = 0.0;
uniform float flow = 1.0;         // 速度线往前流多快
uniform float len_m = 4.0;
uniform float scallop = 1.0;      // 扇贝边鼓多少（新月 0：光滑）
uniform float taper = 1.0;        // 云带尾巴收细（新月 0）
uniform float lines = 1.0;        // 速度线有没有
uniform vec2 near_fade = vec2(0.6, 1.8);

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

float h1(float n) {
	return fract(sin(n * 78.233 + seed * 11.7) * 43758.5453);
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 3.1) * 43758.5453);
}

void fragment() {
	vec3 L = normalize(vec3(-0.45, 0.75, 0.5));
	vec3 col = col_mid.rgb;
	float a = 1.0;
	if (mode < 0.5) {
		// ---- 云团：三档硬色阶 + 迎光一侧的金边 + 背光一侧的深一档 ----
		float ndl = dot(NORMAL, L);
		float fr = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		col = ndl > 0.52 ? col_hi.rgb : (ndl > 0.02 ? col_mid.rgb : col_lo.rgb);
		float lit_side = dot(normalize(NORMAL.xy + vec2(1e-4)), normalize(L.xy));
		col = mix(col, col_rim.rgb, step(1.0 - 0.42 * rim_k, fr) * step(0.15, lit_side));
		col = mix(col, col_lo.rgb * 0.82, step(0.7, fr) * step(lit_side, -0.25));
		float hh = h2(floor(lpos.xz * 3.0) + vec2(floor(lpos.y * 3.0) * 7.0, 0.0));
		a *= step(1.0 - fade, hh * 0.98 + 0.01);
	} else {
		// ---- 云带 / 云环：扇贝边 + 三档 + 金边 + 墨边 + 速度线 ----
		float u = UV.x;
		float v = UV.y;
		float m = u * len_m;
		float tp = 1.0;
		if (mode < 1.5 && taper > 0.5) {
			tp = mix(0.28, 1.0, smoothstep(0.0, 0.4, u)) * mix(1.0, 0.82, smoothstep(0.88, 1.0, u));
		}
		float bump = abs(sin(m * 1.9 + seed * 2.0)) * 0.75 + 0.25 * abs(sin(m * 4.3 + seed));
		float edge = tp * mix(1.0, 0.7 + 0.3 * bump, scallop);
		float e = abs(v - 0.5) * 2.0;
		a *= step(e, edge);
		float k = e / max(edge, 0.01);
		float side = v - 0.5;
		col = k < 0.5 ? col_hi.rgb : col_mid.rgb;
		col = mix(col, col_lo.rgb, step(0.42, k) * step(side, 0.0));
		col = mix(col, col_rim.rgb, step(1.0 - 0.24 * rim_k, k) * step(0.0, side));
		col = mix(col, col_ink.rgb, step(0.9, k));
		// 速度线：横跨 5 道，每道断断续续往前流（硬边，长春花蓝细线）
		float lv = v * 5.0 + 0.3 * sin(m * 0.5 + seed);
		float lane = floor(lv);
		float on_lane = step(abs(fract(lv) - 0.5), 0.06 + 0.05 * h1(lane + 4.0));
		float run = fract(m * (0.18 + 0.12 * h1(lane)) - TIME * flow * (0.6 + 0.6 * h1(lane + 1.0)) + h1(lane + 9.0));
		col = mix(col, col_lo.rgb, on_lane * step(run, 0.38) * step(k, 0.72) * lines);
		// 散：云带从尾巴往头一截截剥掉；云环一块块剥
		float cut = mode < 1.5 ? u : h2(floor(vec2(u * 18.0, v * 3.0)));
		float jt = 0.07 * sin(v * 17.0 + seed) + 0.06 * (h2(vec2(floor(m * 2.5), seed)) - 0.5);
		a *= step(age * 1.15, cut + jt);
		a *= step(1.0 - fade, h2(floor(vec2(m * 2.0, v * 4.0))) * 0.98 + 0.01);
	}
	col = mix(col, col_rim.rgb, clamp(lit, 0.0, 1.0));
	col = mix(col, col_hi.rgb, clamp(glow, 0.0, 1.0) * 0.25) + col_rim.rgb * glow * 0.12;
	// 贴着镜头的切掉（大件从镜头前擦过不糊屏，同飞瀑）
	float nd = length(VERTEX);
	a *= step(mix(near_fade.x, near_fade.y, h2(floor(lpos.xy * 2.0))), nd);
	ALBEDO = col;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
