// 白幽遁形（2026-12-02 第二版，用户：「白幽的特效，用动漫风的渲染去做，现在这个雾气的效果不好」）：动漫风的烟（赛璐璐）。
// 不再是半透明的软雾：实心、三档平涂色（月白亮面 / 薰衣草中间调 / 深紫暗面，交界被噪声撕成毛边），暗面那一侧一道磷青的边光，
// 每一团烟的轮廓一道硬边墨线（主通道里按 N·V 画，第一版用背面外扩的描边，烟崩开的洞里会露出背面的黑壳，改掉了）。散的时候不是变透明，是按噪声「一块块崩掉」（dissolve 0 → 1，硬切），
// 崩口前一窄条亮边（鬼火色）。这是「忍者烟雾弹」那种一坨一坨的漫画烟。
// 不写半透明：depth_draw_opaque，前后叠的烟块互相挡、轮廓清楚。颜色都是 source_color（网页兼容渲染器一样）。
// tone_k：常驻外形（兜帽 / 雾缕 / 雾灵）用深一档的配色时 = 1（亮面压暗）。
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 col_hi : source_color = vec3(0.96, 0.97, 1.0);
uniform vec3 col_mid : source_color = vec3(0.74, 0.72, 0.9);
uniform vec3 col_lo : source_color = vec3(0.38, 0.32, 0.58);
uniform vec3 col_acc : source_color = vec3(0.35, 1.0, 0.85);
uniform vec3 col_ink : source_color = vec3(0.08, 0.05, 0.15);
uniform float line_w = 0.2;          // 墨线占轮廓多宽（N·V 阈值）
uniform float dissolve = 0.0;
uniform float unit = 1.0;
uniform vec2 seed = vec2(0.0);
uniform vec2 near_fade = vec2(1.6, 3.4);      // 贴着镜头的烟按噪声崩掉（实心的烟挡在镜头前会糊屏）
uniform float flash = 0.0;
uniform float rim_k = 1.0;
uniform float tone_k = 0.0;

varying vec3 lp;
varying vec3 wn;

void vertex() {
	lp = VERTEX * unit;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 q = vec2(lp.x + lp.z * 0.55, lp.y - lp.z * 0.35) * 0.9 + seed;
	float n = texture(noise_tex, q + vec2(0.0, -TIME * 0.05)).r;
	float nearcut = 1.0 - smoothstep(near_fade.x, near_fade.y, length(VERTEX));
	if (n < max(dissolve, nearcut)) {
		discard;
	}
	vec3 N = normalize(wn);
	vec3 L = normalize(vec3(-0.45, 0.85, 0.3));
	float ndl = dot(N, L) + (n - 0.5) * 0.35;
	vec3 hi = mix(col_hi, col_mid, tone_k);
	vec3 mid = mix(col_mid, col_lo, tone_k * 0.7);
	vec3 c = ndl > 0.42 ? hi : (ndl > -0.12 ? mid : col_lo);
	// 暗面那一侧的轮廓一道鬼火边光（硬边）
	float nv = abs(dot(NORMAL, VIEW));
	float rim = step(nv, 0.3) * step(ndl, 0.2);
	c = mix(c, col_acc, rim * 0.85 * rim_k);
	// 崩口前一窄条亮边
	float eb = step(0.002, dissolve) * step(n, dissolve + 0.07);
	c = mix(c, col_acc, eb);
	c = mix(c, hi, flash * 0.6);
	// 轮廓墨线（硬边，被噪声轻轻抖一下，像毛笔勾的）
	c = mix(c, col_ink, step(nv, line_w + (n - 0.5) * 0.06));
	ALBEDO = c;
}
