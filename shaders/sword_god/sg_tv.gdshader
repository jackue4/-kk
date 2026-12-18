// 振刀那一瞬的「老旧黑白电视」（scripts/sword_god/sg_zhen.gd，2026-12-18 负责人参考图二）：读整屏画面 ——
//   · 转灰度、拉高反差（亮的更亮、暗的压黑），不是闪白：最亮也就到原画面最亮那一档；
//   · 一道道细扫描线 + 颗粒噪点（seed 一秒跳二十几次，像胶片 / 电视雪花那样一格一格变）；
//   · 偶尔几条横带左右错一下（tear），一道淡淡的亮带从上往下滚；四角压暗；
//   · 桌面档再叠一层往右错开的淡重影（老电视的鬼影）；手机档（lite = 1）只读一次屏幕。
// amt = 0 时脚本直接把这层藏掉，不读屏。HUD 在它上面那层，保持彩色（参考图二）。
shader_type canvas_item;

uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear;
uniform float amt = 0.0;               // 0 = 原画面，1 = 全黑白电视
uniform float seed = 0.0;
uniform float tear = 0.0;              // 横带错位 0~1
uniform float roll = 0.0;              // 滚动亮带的位置（0~1，从上往下）
uniform float con = 1.75;              // 反差
uniform float lite = 0.0;

float h21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536));
	uint h = q.x * 1664525u + q.y * 1013904223u;
	h ^= h >> 16u;
	h *= 2246822519u;
	h ^= h >> 13u;
	h *= 3266489917u;
	h ^= h >> 16u;
	return float(h & 16777215u) / 16777215.0;
}

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
	vec2 uv = SCREEN_UV;
	float sd = floor(seed * 61.0);
	// 横带错位
	float band = floor(uv.y * mix(14.0, 38.0, h21(vec2(sd, 5.0))));
	float sh = 0.0;
	if (lite < 0.5 && h21(vec2(band, sd)) > 1.0 - tear * 0.3) {
		sh = (h21(vec2(band, sd + 17.0)) - 0.5) * 0.05 * tear;
	}
	// 整屏极轻的上下抖（信号不稳）
	uv.y += (h21(vec2(sd, 9.0)) - 0.5) * 0.004 * amt * (1.0 - lite);
	uv.x += sh;
	vec3 c = texture(scr, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
	float l = luma(c);
	if (lite < 0.5) {
		// 鬼影：往右错开一点的淡影
		float g = luma(texture(scr, clamp(uv + vec2(0.006, 0.0), vec2(0.0), vec2(1.0))).rgb);
		l = mix(l, max(l, g), 0.35);
	}
	// 反差：压黑、拉亮（S 曲线）。中点往暗处挪、最亮封顶 0.9：一整屏亮灰就成了闪白（不许全屏闪白）
	l = clamp((l - 0.50) * con + 0.40, 0.0, 1.0);
	l = l * l * (3.0 - 2.0 * l) * 0.9;
	// 扫描线：三个像素一条
	float sl = 0.80 + 0.20 * sin(FRAGCOORD.y * 2.0944);
	l *= sl;
	// 颗粒
	float gr = h21(FRAGCOORD.xy * 0.5 + vec2(sd * 37.0, sd * 91.0)) - 0.5;
	l += gr * 0.16;
	// 滚动亮带
	l += 0.07 * exp(-pow((uv.y - roll) * 7.0, 2.0));
	// 四角压暗
	vec2 cd = SCREEN_UV - vec2(0.5);
	l *= 1.0 - 0.75 * dot(cd, cd);
	// 微微偏冷的灰（老显像管），不是纯灰
	vec3 tv = vec3(l) * vec3(0.96, 0.99, 1.04);
	COLOR = vec4(mix(c, clamp(tv, 0.0, 1.0), clamp(amt, 0.0, 1.0)), 1.0);
}
