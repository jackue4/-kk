shader_type spatial;
// 一剑开天门 · 地上留下的那一大片焦痕（scripts/heroes/cg_ruin.gd）：劈开的那一线 + 地爆天星炸出来的一大圈，
// 边是参差的，里面一道道龟裂 —— 刚炸开时裂缝里烧着赤光，慢慢冷成黑缝。面片平铺在地上，x 轴朝劈的方向，单位是米。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float alpha = 1.0;
uniform float size = 48.0;            // 面片半边长（米）
uniform float line_a = -20.0;         // 那一线：从哪到哪（沿 x，米）
uniform float line_b = 20.0;
uniform float line_w = 5.0;           // 两边各多宽
uniform float line_k = 0.0;           // 劈开了几成（从 a 往 b）
uniform float disc_x = 0.0;           // 那一大圈的圆心（沿 x，米）
uniform float disc_r = 30.0;
uniform float disc_k = 0.0;           // 炸开了几成
uniform float heat = 0.0;
uniform float dusk = 0.0;
uniform float seed = 0.0;
uniform vec4 c_day : source_color = vec4(0.16, 0.14, 0.15, 1.0);
uniform vec4 c_night : source_color = vec4(0.035, 0.0, 0.06, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.1, 0.2, 1.0);
uniform vec4 c_core : source_color = vec4(1.0, 0.8, 0.82, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 离最近的格子边多远（龟裂的缝）
float cell_edge(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash2(i + g);
			float d = length(g + o - f);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return f2 - f1;
}

void fragment() {
	vec2 q = (UV * 2.0 - 1.0) * size;
	float nz = vnoise(q * 0.17 + seed * 17.0);
	float nz2 = vnoise(q * 0.62 + seed * 5.0);
	float lb = mix(line_a, line_b, line_k);
	float dx = max(max(line_a - q.x, q.x - lb), 0.0);
	float dl = length(vec2(dx, q.y)) / line_w + (1.0 - step(0.001, line_k)) * 100.0;
	float dd = length(vec2(q.x - disc_x, q.y)) / max(disc_r * disc_k, 0.001);
	float d = min(dl, dd) + (nz - 0.5) * 0.46 + (nz2 - 0.5) * 0.14;
	float body = 1.0 - smoothstep(0.86, 1.0, d);
	if (body < 0.004) {
		discard;
	}
	float e1 = cell_edge(q * 0.15 + seed * 3.0);
	float e2 = cell_edge(q * 0.47 + 7.0);
	float crack = max(1.0 - smoothstep(0.0, 0.085, e1), (1.0 - smoothstep(0.0, 0.07, e2)) * 0.6 * (1.0 - smoothstep(0.3, 0.9, d)));
	vec3 base = mix(c_day.rgb, c_night.rgb, dusk) * (0.82 + 0.36 * nz2);
	float hk = clamp(heat * (1.35 - d * 0.6), 0.0, 1.0);
	vec3 hot = mix(c_hot.rgb, c_core.rgb, smoothstep(0.75, 1.0, hk));
	vec3 col = mix(base, base * 0.3, crack * (1.0 - hk));
	col = mix(col, hot, crack * hk);
	// 劈开的那一道口子本身：一条细缝，烧着的时候白热，冷了是黑的
	float seam = (1.0 - smoothstep(0.0, 0.3 + nz * 0.35, abs(q.y + (nz2 - 0.5) * 0.8))) * step(dx, 0.001) * step(0.001, line_k);
	col = mix(col, mix(vec3(0.012, 0.005, 0.02), c_core.rgb, clamp(heat * 1.6, 0.0, 1.0)), seam);
	ALBEDO = col;
	ALPHA = alpha * body * mix(0.74, 0.94, max(crack, seam));
}
