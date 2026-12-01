shader_type canvas_item;
// 图鉴古卷 · 纸（2026-11-30，scripts/inherit/codex_page_art.gd）：2D 小视口里每页最底下那一层，只在这页内容变了时画一次。
// 做旧宣纸：米黄底 + 大块的深浅 + 细纤维 + 四边 / 四角的旧色和水渍 + 稀稀的霉点；fleck = 洒金（天 / 神卷更多）；tone = 这一卷淡淡的底色。

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 tone : source_color = vec3(1.0);
uniform float fleck = 0.2;
uniform float seed = 0.0;
uniform float spine_side = 0.0;        // 书脊在这页的哪边（0 = 左，1 = 右）：靠书脊那一边略暗

float hash21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(4096));
	uint n = q.x * 1597334673u + q.y * 3812015801u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	n = (n ^ (n >> 13u)) * 3266489917u;
	n ^= n >> 16u;
	return float(n) * (1.0 / 4294967295.0);
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * vec2(3.0, 4.0);
	float n1 = texture(noise_tex, p * 0.21 + seed).r;
	float n2 = texture(noise_tex, p * 0.9 + seed * 1.7).r;
	float fib = texture(noise_tex, vec2(p.x * 7.0 + n1 * 0.3, p.y * 0.55) + seed * 2.3).r;
	float fib2 = texture(noise_tex, vec2(p.x * 0.6, p.y * 9.0 + n2 * 0.2) + seed * 3.1).r;
	vec3 c = vec3(0.925, 0.868, 0.735);
	c *= 0.93 + 0.11 * n1;
	c += (fib - 0.5) * 0.045 + (fib2 - 0.5) * 0.03;
	// 四边的旧色：边缘更黄更暗，边界被噪声咬得不齐
	vec2 e = min(uv, 1.0 - uv);
	float edge = min(e.x * 0.75, e.y);
	float age = 1.0 - smoothstep(0.0, 0.11 + 0.07 * n2, edge);
	c = mix(c, c * vec3(0.78, 0.66, 0.46), age * 0.62);
	// 水渍：一两片略深的晕（没有边线）
	float st = texture(noise_tex, p * 0.11 + vec2(seed * 5.1, 0.3)).r;
	c *= 1.0 - 0.05 * smoothstep(0.55, 0.8, st);
	// 霉点
	vec2 g = p * 26.0;
	float h = hash21(g + seed * 91.0);
	float sp = step(0.996, h) * (1.0 - smoothstep(0.1, 0.45, length(fract(g) - 0.5)));
	c = mix(c, vec3(0.6, 0.42, 0.24), sp * 0.45);
	// 洒金
	vec2 g2 = p * 58.0;
	float h2 = hash21(g2 + seed * 37.0 + 11.0);
	float fl = step(1.0 - 0.012 * fleck, h2) * (1.0 - smoothstep(0.1 + 0.3 * fract(h2 * 91.7), 0.5, length(fract(g2) - 0.5 + (vec2(fract(h2 * 13.3), fract(h2 * 57.1)) - 0.5) * 0.4)));
	c = mix(c, vec3(0.93, 0.74, 0.34), fl * 0.85);
	// 靠书脊那一边暗一点
	float sx = mix(uv.x, 1.0 - uv.x, spine_side);
	c *= 0.9 + 0.1 * smoothstep(0.0, 0.16, sx);
	c *= tone;
	COLOR = vec4(c, 1.0);
}
