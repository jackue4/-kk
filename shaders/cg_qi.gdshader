// 苍鸿（剑）E「无限剑气」（2026-12-14 第二版，_tasks/sword_skills/DESIGN.md）：飞出去的那一道月牙剑气 + 脚下的状态量表。
// 负责人：「剑气的打击感跟特效都好差……重点优化一下这块的视觉表现，特效品质」。
// 第一版借的是 M1 的飞行刀光：一张躺在挥剑平面里的薄片，从身后的跟随机位看过去正好是侧着的，只剩一条线。
// 这一版一道剑气是两张片交叉着（scripts/heroes/cg_qi_fx.gd 的网格）：
//   v_mode 0  月牙：躺在挥剑平面里，前缘一道白刃、身子是主色、尾巴撕成一条条的流丝（从上面 / 侧面看的是它）
//   v_mode 1  刃面：沿着同一条前缘、立在月牙平面上的一道弧形的墙，正中白热、两边主色（从身后看的是它：一整面迎着飞出去的光刃）
//   v_mode 2  量表：平铺在脚下的一圈，按 frac 顺时针剩多少亮多少（剑气状态还剩多久，一眼看得见）
// 颜色四档平涂（c0 白芯 → c1 → c2 主色 → c3 深），不做柔和渐变：和游戏的赛璐璐画面一个路子。
// blend_mix：天是亮的，加色混合上去会发灰。噪声用整数哈希（两档渲染器 / 手机上结果一致）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float mode_u = -1.0;       // >= 0：整张片都按这个模式画（量表用的是普通面片，没有 UV2）
uniform float fade = 1.0;
uniform float age = 0.0;           // 0 → 1：飞了多久（尾巴跟着拉长、撕开）
uniform float seed = 0.0;
uniform float frac = 1.0;          // 量表：还剩几成
uniform vec4 c0 : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c1 : source_color = vec4(0.8, 0.95, 1.0, 1.0);
uniform vec4 c2 : source_color = vec4(0.35, 0.75, 1.0, 1.0);
uniform vec4 c3 : source_color = vec4(0.1, 0.25, 0.7, 1.0);

varying float v_mode;

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash1(float a, float b) {
	return float(hash_u(uint(int(a) + 4096) * 1973u + uint(int(b) + 4096) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

// 折线噪声：整数点上取随机、中间直线连
float zig(float x, float k) {
	float i = floor(x);
	return mix(hash1(i, k), hash1(i + 1.0, k), x - i);
}

void vertex() {
	v_mode = mode_u >= 0.0 ? mode_u : UV2.x;
}

void fragment() {
	float sd = floor(seed * 97.0);
	float tick = floor(TIME * 16.0);
	vec3 col = c2.rgb;
	float a = 0.0;
	if (v_mode < 0.5) {
		// 月牙：UV.x 沿弧 0 → 1，UV.y 0 前缘 → 1 尾巴
		float x = UV.x;
		float y = UV.y;
		float tip = smoothstep(0.0, 0.14, x) * smoothstep(1.0, 0.86, x);
		float id = floor(x * 38.0);
		float h = hash1(id, sd);
		float h2 = hash1(id, sd + 31.0 + tick);
		// 每一条流丝的尾巴长短不一；飞得越久越长
		float len = mix(0.3, 1.0, h) * mix(0.5, 1.0, clamp(age * 3.0, 0.0, 1.0));
		float body = 1.0 - smoothstep(len * 0.7, len, y);
		// 尾巴上隔一条断一条，越往后断得越多、还一闪一闪地换
		float torn = mix(1.0, step(0.25 + 0.6 * y, mix(h, h2, 0.5)), smoothstep(0.22, 0.55, y));
		a = body * torn * tip;
		col = mix(c1.rgb, c2.rgb, step(0.27, y));
		col = mix(col, c3.rgb, step(0.55 + 0.2 * h, y));
		// 身子里一道跳着的细电弧（不是一块平平的色）
		float arc_y = 0.36 + 0.17 * (zig(x * 11.0 + tick * 1.7, sd + 60.0) - 0.5);
		float arc = (1.0 - step(0.02, abs(y - arc_y))) * step(y, len * 0.66);
		col = mix(col, c0.rgb, arc);
		// 前缘：一道白刃，后面跟一道细细的深色勾线（平涂的画面靠它把刃口托出来）
		float core = 1.0 - step(0.11, y);
		float ink = step(0.11, y) * (1.0 - step(0.14, y));
		col = mix(col, c3.rgb, ink * 0.85);
		col = mix(col, c0.rgb, core);
		a = max(a, (core + ink) * tip);
	} else if (v_mode < 1.5) {
		// 刃面：UV.x 沿弧，UV.y 0.5 是正中
		float x = UV.x;
		float v = abs(UV.y - 0.5) * 2.0;
		float tip = smoothstep(0.0, 0.1, x) * smoothstep(1.0, 0.9, x);
		// 上下两条边各自参差（一格一格跳着变）
		float side = step(0.5, UV.y);
		float w = 0.5 + 0.5 * zig(x * 13.0 + tick * 0.9, sd + side * 17.0);
		float q = v / max(w, 0.05);
		col = c3.rgb;
		col = mix(col, c2.rgb, 1.0 - step(0.82, q));
		col = mix(col, c1.rgb, 1.0 - step(0.5, q));
		col = mix(col, c0.rgb, 1.0 - step(0.2, q));
		a = (1.0 - step(1.0, q)) * tip;
	} else {
		// 量表：平铺的一圈
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.x, -p.y) / 6.28318 + 0.5;
		float ring = step(0.8, r) * (1.0 - step(0.93, r));
		float on = step(ang, frac);
		float notch = 1.0 - step(0.9, fract(ang * 30.0));
		float fill = ring * on * notch;
		float track = ring * 0.2;
		// 里面一圈转着的短划
		float in_ring = step(0.66, r) * (1.0 - step(0.7, r));
		float dash = in_ring * step(0.55, fract(ang * 14.0 + TIME * 0.35)) * 0.55;
		// 走到哪了：那一格亮成白的
		float head = ring * (1.0 - step(0.035, abs(ang - frac))) * step(0.001, frac);
		col = mix(c2.rgb, c1.rgb, fill);
		col = mix(col, c0.rgb, head);
		a = max(max(fill * 0.9, track), max(dash, head));
	}
	ALBEDO = col;
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
