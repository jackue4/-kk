// 苍鸿（剑）觉醒终结「一剑开天门」第十二版（2026-12-15，scripts/heroes/cg_gate.gd）：甩下去的那柄通天长剑光。
// 负责人：「觉醒大招最后落下的剑，不够长，按照图一来还原」。图一：从手里一个点开始、越远越宽、一直伸出画面的一道光 ——
//   砍下去的那一侧是一条笔直的白热刃口；身子里是一道道顺着剑身拉长、都从手里那个点散出来的亮带，中间露着底色；
//   背着砍的那一侧没有硬边，是被甩在后面的一片火舌；贴着外面再有一层淡淡的光晕。
// 一张面片（下边是手、上边是剑梢，UV.y 1 → 0）。s = 离中线几个半宽，所以所有的丝天生往手里收。沿剑身的花纹按米算（m）：剑再长也不会被拉糊。
//   lead 砍的方向在面片的哪一侧（±1）；open 张多宽；rise 从手里冲到梢；fade 一条条断开散掉；heat 往白热推
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float open = 1.0;
uniform float rise = 1.0;
uniform float fade = 0.0;
uniform float heat = 0.0;
uniform float lead = 1.0;
uniform float len = 240.0;
uniform float w0 = 0.004;                  // 手里那一头的半宽（占面片半宽）
uniform float w1 = 0.36;                   // 梢上的半宽
uniform float flow = 1.0;
uniform float seed = 0.0;
uniform float alpha = 1.0;
uniform vec4 c_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.7, 0.8, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.05, 0.16, 1.0);
uniform vec4 c_edge : source_color = vec4(0.5, 0.0, 0.1, 1.0);
uniform vec4 c_rim : source_color = vec4(1.0, 0.2, 0.9, 1.0);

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

void fragment() {
	float x = (UV.x - 0.5) * 2.0 * lead;
	float y = 1.0 - UV.y;
	float w = max((w0 + (w1 - w0) * y) * open, 1e-4);
	float s = x / w;
	if (s > 1.7 || s < -2.7) {
		discard;
	}
	float m = y * len;
	float t = TIME * flow;
	float so = seed * 37.0;
	float n1 = vnoise(vec2(s * 2.3 + so, m * 0.05 - t * 3.0));
	float n2 = vnoise(vec2(s * 6.5 + so * 1.7, m * 0.075 - t * 5.0));
	float n3 = vnoise(vec2(s * 17.0 + so * 2.3, m * 0.045 - t * 6.5));
	float st = n1 * 0.5 + n2 * 0.32 + n3 * 0.18;
	// 身子：砍的那一侧一条直边；背着的那一侧参差
	float aa = max(fwidth(s) * 1.2, 0.012);
	float in_lead = 1.0 - smoothstep(1.0 - aa, 1.0, s);
	float back = s + 0.78 + (st - 0.5) * 1.1;
	float in_body = in_lead * smoothstep(0.0, 0.16, back);
	// 多热：刃口最热，身子里一条条亮带，越靠背越冷
	float band = st + 0.13 * s + heat * 0.1;
	float hot = smoothstep(0.47, 0.56, band);
	float core = smoothstep(0.63, 0.7, band);
	float blade = smoothstep(0.7, 0.8, s + (n2 - 0.5) * 0.22);
	vec3 col = mix(c_edge.rgb, c_body.rgb, smoothstep(0.02, 0.34, back));
	col = mix(col, c_body.rgb * 0.72, (1.0 - smoothstep(0.3, 0.42, st)) * 0.7);
	col = mix(col, c_rim.rgb, smoothstep(0.62, 0.8, vnoise(vec2(s * 3.4 + so + 5.0, m * 0.035 - t * 2.0))) * (1.0 - hot) * 0.6);
	col = mix(col, c_hot.rgb, hot);
	col = mix(col, c_core.rgb, max(core, blade));
	// 刃口外沿一丝亮粉，不然白边直接贴着夜空太生
	col = mix(col, c_hot.rgb, smoothstep(0.95, 0.99, s) * 0.8);
	float a = in_body;
	// 甩在后面的火舌：一舌一舌往梢上斜着拖
	float bs = -s - 0.55;
	float fs = s * 1.5 + m * 0.012;
	float f1 = vnoise(vec2(fs * 1.5 + so + 11.0, m * 0.055 - t * 2.2)) * 0.62 + vnoise(vec2(fs * 4.2 + so + 3.0, m * 0.11 - t * 3.6)) * 0.38;
	float th = mix(0.12, 0.74, clamp(bs / 1.9, 0.0, 1.0));
	float fl = smoothstep(th, th + 0.16, f1) * step(0.0, bs) * (1.0 - smoothstep(1.5, 2.05, bs));
	vec3 fc = mix(c_edge.rgb, c_body.rgb, smoothstep(th + 0.04, th + 0.24, f1));
	fc = mix(fc, c_hot.rgb, smoothstep(th + 0.34, th + 0.5, f1) * 0.8);
	float fa = fl * mix(0.95, 0.6, clamp(bs / 1.9, 0.0, 1.0));
	col = mix(mix(fc, col, a), col, step(0.999, a));
	a = max(a, fa);
	// 光晕
	float ds = max(s - 1.0, -s - 0.8);
	float halo = exp(-max(ds, 0.0) * (s > 0.0 ? 4.5 : 1.8)) * 0.46;
	halo *= (1.0 - smoothstep(1.2, 1.7, s)) * (1.0 - smoothstep(2.0, 2.7, -s));
	col = mix(c_body.rgb, col, clamp(a / max(a + halo * (1.0 - a), 1e-3), 0.0, 1.0));
	a = a + halo * (1.0 - a);
	// 手里那一头：全收成一点白
	float root = 1.0 - smoothstep(2.0, 13.0, m);
	col = mix(col, c_core.rgb, root * in_body);
	// 从手里冲到梢
	float head = m - rise * (len + 20.0) + (n2 - 0.5) * 14.0;
	a *= 1.0 - smoothstep(-6.0, 0.0, head);
	a *= 1.0 - smoothstep(0.93, 1.0, y);
	// 散：一条条断开
	a *= 1.0 - smoothstep(st - 0.1, st + 0.12, fade * 1.25 - 0.12);
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
