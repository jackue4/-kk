// 苍鸿（剑）觉醒终结「一剑开天门」第四版（2026-12-14 晚，scripts/heroes/cg_gate.gd）：地上的那一层。
// 参考视频里落点周围的地面是一片赤红，深色的裂纹像血管一样从落点往四面八方爬；正中一道白光顺着地面笔直地拉过去，上面跳着火星。
// 一张平铺的面片（脚本自己建的网格：UV × 2 − 1 = 面片上的位置，x 沿劈的方向，y 横着），全部按到正中的距离和方位角来画：
//   glow      赤色的底光（正中发粉）
//   crack     0 → 1 裂纹从正中往外爬到多远；沿半径拉长的噪声取「山脊」，线细、会分叉、越远越淡
//   line_k    顺着 x 轴的一线白光（line_a ~ line_b 这一段）+ 两边跳动的火色
//   jag / line_w  第五版（照视频一结尾：一道赤亮的口子横着劈过整片地）：jag > 0 那一线变成锯齿状的裂口，line_w 把它加粗
//   ring_*    一圈细环（蓄力时告诉对手这一剑落在哪：圆心 ring_c、半径 ring_r）
//   wave_*    从面片正中往外荡的一圈冲击（圆环 + 里面一片渐淡的白）
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float alpha = 1.0;
uniform float glow = 0.0;
uniform float crack = 0.0;
uniform float line_k = 0.0;
uniform float line_a = -1.0;
uniform float line_b = 1.0;
uniform float jag = 0.0;
uniform float line_w = 1.0;
uniform float ring_k = 0.0;
uniform vec2 ring_c = vec2(0.0, 0.0);
uniform float ring_r = 0.3;
uniform float wave_k = 0.0;
uniform float wave_r = 0.0;
uniform float seed = 0.0;
uniform vec4 c_red : source_color = vec4(1.0, 0.04, 0.14, 1.0);
uniform vec4 c_pink : source_color = vec4(1.0, 0.5, 0.78, 1.0);
uniform vec4 c_vein : source_color = vec4(0.22, 0.0, 0.04, 1.0);
uniform vec4 c_fire : source_color = vec4(1.0, 0.62, 0.2, 1.0);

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

float vnoise_p(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, period);
	float x1 = mod(i.x + 1.0, period);
	float a = hash1(x0, i.y);
	float b = hash1(x1, i.y);
	float c = hash1(x0, i.y + 1.0);
	float d = hash1(x1, i.y + 1.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float an = atan(p.y, p.x) / 6.2831853 + 0.5;
	float so = seed * 23.0;
	vec3 col = c_red.rgb;
	float a = 0.0;
	// 底光：正中发粉，往外是赤，带一圈放射的细丝
	float ray = vnoise_p(vec2(an * 120.0, r * 2.0 - TIME * 0.6 + so), 120.0);
	float g = exp(-r * 3.4) * (0.75 + 0.5 * ray);
	col = mix(c_red.rgb, c_pink.rgb, smoothstep(0.25, 0.9, exp(-r * 5.5)));
	a = clamp(g * 1.25, 0.0, 1.0) * glow;
	// 裂纹：两层（粗的主脉 + 细的支脉），方位角先被一层慢噪声拧一下，线才会弯、会分叉
	float twist = vnoise(vec2(p.x * 3.0 + so, p.y * 3.0 - so)) - 0.5;
	float n1 = vnoise_p(vec2(an * 18.0 + twist * 2.4, r * 2.2 + so), 18.0);
	float n2 = vnoise_p(vec2(an * 44.0 + twist * 5.0, r * 4.6 + so + 9.0), 44.0);
	float w1 = 0.035 + 0.02 * r;
	float v1 = 1.0 - smoothstep(0.0, w1, abs(n1 - 0.5));
	float v2 = (1.0 - smoothstep(0.0, w1 * 0.7, abs(n2 - 0.5))) * 0.7;
	float reach = smoothstep(crack, crack - 0.3, r) * smoothstep(0.015, 0.09, r) * step(0.001, crack);
	float vein = max(v1, v2) * reach;
	col = mix(col, c_vein.rgb, vein);
	a = max(a, vein * 0.88);
	// 顺着 x 轴的一线白光：白芯 + 火色的光晕（一跳一跳）
	float on = smoothstep(line_a, line_a + 0.06, p.x) * (1.0 - smoothstep(line_b - 0.1, line_b, p.x));
	float jz = (vnoise(vec2(p.x * 13.0 + so, 3.0)) - 0.5) + (vnoise(vec2(p.x * 41.0 + so, 7.0)) - 0.5) * 0.45;
	float lz = abs(p.y - jag * jz) / max(line_w, 0.01);
	float core = exp(-lz * lz * 26000.0);
	float fl = vnoise(vec2(p.x * 46.0 - TIME * 5.0, lz * 110.0 + so));
	float halo = exp(-lz * lz * 900.0) * (0.35 + 0.9 * fl);
	vec3 lc = mix(c_fire.rgb, vec3(1.0), clamp(core * 1.6, 0.0, 1.0));
	float la = clamp(max(core, halo * 0.8), 0.0, 1.0) * on * line_k;
	col = mix(col, lc, la);
	a = max(a, la);
	// 那一圈告诉对手落点的细环
	float dr = length(p - ring_c) - ring_r;
	float rg = exp(-dr * dr * 9000.0) + exp(-dr * dr * 500.0) * 0.25;
	float ra = clamp(rg, 0.0, 1.0) * ring_k;
	col = mix(col, mix(c_pink.rgb, vec3(1.0), 0.4), ra);
	a = max(a, ra);
	// 往外荡的一圈冲击：亮的环 + 里面一片渐淡的白
	float dw = r - wave_r;
	float wr = exp(-dw * dw * 2600.0);
	float disc = (1.0 - smoothstep(wave_r - 0.05, wave_r, r)) * 0.5;
	float wa = clamp(wr + disc, 0.0, 1.0) * wave_k;
	col = mix(col, vec3(1.0), wa);
	a = max(a, wa);
	a *= 1.0 - smoothstep(0.82, 1.0, r);
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
