// 撤离演出的「屏幕闪烁」（scripts/extract_cine.gd，2026-12-14）：一张全屏 ColorRect，读整屏画面做信号干扰式的闪：
//   · RGB 三色错开（越靠屏幕边错得越多，参考视频里墙角那圈红绿边）；
//   · 一条条横带随机左右错位；
//   · 整屏色偏（偏蓝紫 / 偏绿）+ 亮度忽明忽暗（不闪白：亮度最多到 1.2 倍）。
// amt = 0 时脚本直接把这层藏掉，不读屏。
shader_type canvas_item;

uniform sampler2D scr : hint_screen_texture, filter_linear;
uniform float amt = 0.0;               // 干扰强度 0~1（脚本按时间线一阵一阵给）
uniform float seed = 0.0;              // 每一跳换一次
uniform float bright = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float tear = 0.0;              // 横带错位强度 0~1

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

void fragment() {
	vec2 uv = SCREEN_UV;
	float sd = floor(seed * 97.0);
	// 横带错位：屏幕分成高矮不一的横带，抽中的那几条左右挪
	float band = floor(uv.y * mix(18.0, 46.0, h21(vec2(sd, 3.0))));
	float pick = h21(vec2(band, sd));
	float sh = 0.0;
	if (pick > 1.0 - tear * 0.35) {
		sh = (h21(vec2(band, sd + 11.0)) - 0.5) * 0.09 * tear;
	}
	uv.x += sh;
	// 三色错开：中心少、边上多
	vec2 cd = uv - vec2(0.5);
	vec2 ca = cd * (0.028 + 0.07 * dot(cd, cd)) * amt + vec2(abs(sh) * 0.35, 0.0);
	vec3 c;
	c.r = texture(scr, clamp(uv + ca, vec2(0.0), vec2(1.0))).r;
	c.g = texture(scr, clamp(uv, vec2(0.0), vec2(1.0))).g;
	c.b = texture(scr, clamp(uv - ca, vec2(0.0), vec2(1.0))).b;
	// 错位那几条带稍微提亮、偏色，像信号撕开
	if (sh != 0.0) {
		c = mix(c, c.gbr * 1.15, 0.35);
	}
	c *= tint * bright;
	COLOR = vec4(c, 1.0);
}
