// 赛璐璐「团块」：烟雾弹 / 云团 / 尘团 / 爆炸火球 / 能量球。忍者烟雾弹那种一坨一坨的漫画烟。
//   · 实心、三档平涂（亮面 / 中间调 / 暗面），交界被噪声撕成毛边
//   · 暗面一侧的轮廓一道 col_acc 边光（硬边）
//   · 每团的轮廓一道墨线：在主通道里按 N·V 画（别用背面外扩的描边 —— 团块崩开的洞里会露出背面的黑壳）
//   · 消散 = 按噪声一块块崩掉（dissolve 0→1，硬切），崩口前一窄条亮边；不是变透明
//   · 贴着镜头的部分按噪声崩掉（实心的烟挡在镜头前会糊屏）
// 网格：光滑的球 / 椭球（法线要朝外！绕序反了 + cull_disabled 会让整团显示成暗面色）。
// noise_tex：一张可平铺的灰度噪声（NoiseTexture2D + seamless 即可）。
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 col_hi : source_color = vec3(0.96, 0.97, 1.0);
uniform vec3 col_mid : source_color = vec3(0.74, 0.72, 0.9);
uniform vec3 col_lo : source_color = vec3(0.38, 0.32, 0.58);
uniform vec3 col_acc : source_color = vec3(0.35, 1.0, 0.85);    // 边光 / 崩口亮边
uniform vec3 col_ink : source_color = vec3(0.08, 0.05, 0.15);
uniform float line_w = 0.2;          // 墨线占轮廓多宽（N·V 阈值），0 = 不画
uniform float dissolve = 0.0;
uniform float unit = 1.0;            // 噪声尺度（团越大给越小）
uniform vec2 seed = vec2(0.0);
uniform vec2 near_cut = vec2(1.6, 3.4);
uniform float flash = 0.0;
uniform float rim_k = 1.0;
uniform float tone_k = 0.0;          // 1 = 整体压暗一档（常驻在角色身上、要在浅色上读得出时用）

varying vec3 lp;
varying vec3 wn;

void vertex() {
	lp = VERTEX * unit;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 q = vec2(lp.x + lp.z * 0.55, lp.y - lp.z * 0.35) * 0.9 + seed;
	float n = texture(noise_tex, q + vec2(0.0, -TIME * 0.05)).r;
	float nearcut = 1.0 - smoothstep(near_cut.x, near_cut.y, length(VERTEX));
	if (n < max(dissolve, nearcut)) {
		discard;
	}
	vec3 N = normalize(wn);
	vec3 L = normalize(vec3(-0.45, 0.85, 0.3));
	float ndl = dot(N, L) + (n - 0.5) * 0.35;
	vec3 hi = mix(col_hi, col_mid, tone_k);
	vec3 mid = mix(col_mid, col_lo, tone_k * 0.7);
	vec3 c = ndl > 0.42 ? hi : (ndl > -0.12 ? mid : col_lo);
	float nv = abs(dot(NORMAL, VIEW));
	float rim = step(nv, 0.3) * step(ndl, 0.2);
	c = mix(c, col_acc, rim * 0.85 * rim_k);
	float eb = step(0.002, dissolve) * step(n, dissolve + 0.07);
	c = mix(c, col_acc, eb);
	c = mix(c, hi, flash * 0.6);
	c = mix(c, col_ink, step(nv, line_w + (n - 0.5) * 0.06));
	ALBEDO = c;
}
