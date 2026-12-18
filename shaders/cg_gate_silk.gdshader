// 苍鸿（剑）觉醒终结「一剑开天门」第四版（2026-12-14 晚，scripts/heroes/cg_gate.gd）：丝绸一样的光流。
// 负责人看完第三版：「美术风格还是很丑……让整个风格看起来更高级，没有这种一块一块的表现，看起来整体不协调……
//   想办法 1：1 还原视频中的这个表现，不要被项目中已有的特效限制你的发挥」。
// 参考视频里砸下去之后是一大蓬光从落点往上绽开：正中是赤的，两边各一道白热的带，再往外是品红 / 紫的丝，中间夹着几道墨色的丝，
// 全都顺着往外流的方向拉成一根根细丝，边上是散开的发丝，没有硬边、没有色块。
// 这张着色器就画这个，贴在一张面片上（下边是根、上边是梢，UV.y 1 → 0）：
//   s = 横向位置 / 这个高度上的宽度  —— 同一个 s 是一根从根流到梢的丝；宽度 = base_w + spread × 高度^curve（curve < 1 是碗形绽开）
//   颜色只按 s 和几层「沿丝拉长」的噪声来定，全部是平滑过渡
//   open  0 → 1 绽开；rise 0 → 1 从根往上长到哪（长到的那一截是白的头）；fade 0 → 1 一根根丝断掉、散掉
//   tone  1 = 全墨（蓄力时绕着人往上飘的墨气）；white 往白热推
// 同一张着色器：落点的那一蓬（base_w 很小、spread 1）、光喷上天的那根柱子（base_w 大、spread 小）、顺着那一线冲出去的光带都用它。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float open = 1.0;
uniform float rise = 1.0;
uniform float fade = 0.0;
uniform float base_w = 0.012;
uniform float spread = 1.0;
uniform float curve = 0.62;
uniform float flow = 1.0;
uniform float seed = 0.0;
uniform float tone = 0.0;
uniform float white = 0.0;
uniform float alpha = 1.0;
uniform float tip = 0.78;                  // 梢上从哪开始淡出（小的光束 / 火柱给小一点：梢收得软，不横着截一道）
uniform vec4 c_red : source_color = vec4(1.0, 0.03, 0.12, 1.0);
uniform vec4 c_deep : source_color = vec4(0.5, 0.0, 0.07, 1.0);
uniform vec4 c_pink : source_color = vec4(1.0, 0.56, 0.72, 1.0);
uniform vec4 c_mag : source_color = vec4(1.0, 0.2, 0.9, 1.0);
uniform vec4 c_vio : source_color = vec4(0.5, 0.2, 1.0, 1.0);
uniform vec4 c_ink : source_color = vec4(0.045, 0.0, 0.035, 1.0);

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash1(float a, float b) {
	return float(hash_u(uint(int(a) + 8192) * 1973u + uint(int(b) + 8192) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

// 平滑的值噪声（格点之间用 smoothstep 插值：没有格子的棱）
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash1(i.x, i.y);
	float b = hash1(i.x + 1.0, i.y);
	float c = hash1(i.x, i.y + 1.0);
	float d = hash1(i.x + 1.0, i.y + 1.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float y = 1.0 - UV.y;
	float t = TIME * flow;
	float so = seed * 37.0;
	float w = base_w + spread * open * pow(max(y, 0.0), curve);
	float s = x / max(w, 1e-4);
	// 整条带子慢慢左右摆
	float sway = (vnoise(vec2(s * 1.5 + so, y * 1.7 - t * 0.3)) - 0.5) * 0.2;
	float s2 = s + sway;
	float as = abs(s2);
	// 三层沿丝拉长的噪声：大的褶 → 丝 → 发丝
	float n_fold = vnoise(vec2(s2 * 4.5 + so * 1.3, y * 1.2 - t * 0.45));
	float n_silk = vnoise(vec2(s2 * 24.0 + so + 11.0, y * 2.0 - t * 0.85));
	float n_hair = vnoise(vec2(s2 * 86.0 + so + 5.0, y * 3.6 - t * 1.5));
	float strand = n_silk * 0.62 + n_hair * 0.38;
	// 赤的身子：褶的暗处压成深赤
	vec3 col = mix(c_deep.rgb, c_red.rgb, smoothstep(0.2, 0.72, n_fold * 0.65 + strand * 0.35));
	// 两道白热的带（位置跟着褶摆；带子里也是一丝一丝的，边上是粉的）
	float bpos = 0.33 + 0.12 * (n_fold - 0.5);
	float band = 1.0 - smoothstep(0.04, 0.2, abs(as - bpos));
	band *= smoothstep(0.12, 0.5, strand + 0.18);
	col = mix(col, c_pink.rgb, smoothstep(0.0, 0.45, band));
	col = mix(col, vec3(1.0), smoothstep(0.3, 0.95, band));
	// 往外：品红 / 紫的丝
	float outer = smoothstep(0.48, 0.7, as);
	float mg = outer * smoothstep(0.38, 0.7, n_silk);
	col = mix(col, mix(c_mag.rgb, c_vio.rgb, smoothstep(0.35, 0.8, n_hair)), mg * 0.92);
	// 外面那一截里再夹几道白丝
	col = mix(col, vec3(1.0), outer * smoothstep(0.78, 0.93, n_hair) * 0.8);
	// 墨丝：几道深的夹在中间
	float inkn = vnoise(vec2(s2 * 8.0 + so * 2.1 + 31.0, y * 0.9 - t * 0.35));
	float inkm = smoothstep(0.66, 0.84, inkn) * smoothstep(0.38, 0.58, as);
	col = mix(col, c_ink.rgb, inkm * 0.92);
	// 根上：一颗白热的星
	float star = exp(-(x * x * 70.0 + y * y * 260.0));
	col = mix(col, vec3(1.0), clamp(star * 1.4, 0.0, 1.0));
	// 往白热推 / 全墨
	col = mix(col, vec3(1.0), clamp(white * (0.45 + 0.55 * strand), 0.0, 1.0));
	vec3 inkc = mix(c_ink.rgb, c_deep.rgb * 0.3, strand * 0.4);
	col = mix(col, inkc, tone);
	// 形：边上散成发丝
	float a = 1.0 - smoothstep(0.66, 1.02, as + (strand - 0.5) * 0.4);
	a *= smoothstep(0.0, 0.025, y);
	// 墨气：不是一整片，只留几缕（丝的亮处才有）
	a *= mix(1.0, smoothstep(0.4, 0.7, n_silk * 0.55 + n_fold * 0.45), tone);
	// 从根往上长：没长到的地方没有，长到的那一截发白
	float head = y - rise * 1.1 + (strand - 0.5) * 0.07;
	a *= 1.0 - smoothstep(-0.05, 0.0, head);
	float hb = (1.0 - smoothstep(0.0, 0.14, -head)) * (1.0 - smoothstep(0.92, 1.0, rise));
	col = mix(col, vec3(1.0), hb * 0.85 * (1.0 - tone));
	// 梢上淡出
	a *= 1.0 - smoothstep(tip, 1.0, y);
	// 散：一根根丝断掉（根上的先断）
	float er = strand * 0.7 + n_fold * 0.3;
	a *= 1.0 - smoothstep(er * 0.85, er * 0.85 + 0.2, fade * 1.1);
	a = max(a, star * (1.0 - fade) * (1.0 - tone));
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
