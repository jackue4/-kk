shader_type canvas_item;
render_mode unshaded;
// 小地图和世界地图的底图（scripts/worldmap/map_view.gd）。底图存的是距离和高度，颜色在这里配；
// 烘法和通道含义见 _tasks/worldmap/plate.py。画布本地坐标就是世界坐标（米）：x = 世界 x，y = 世界 z。
// 顶点色的 r 分三种内容：1 = 底图切片，0.5 = 铺底（切片外面也要有底纹），0.25 = 分圈线（g = 里面有多险），0 = 轨道线。

uniform sampler2D mask : filter_linear, repeat_disable;      // r = 去过没有，g = 第几拍揭开（0 = 早就演过）
uniform vec4 field = vec4(0.0, 0.0, 1.0, 1.0);               // 遮罩左上角的世界坐标、1 / 边长
uniform float wave = 1.0;                                    // 揭开的进度，1 = 全部揭开
uniform vec4 clip = vec4(0.0);                               // 圆角裁切：画布坐标的中心、半宽高；0 = 不裁
uniform float corner = 0.0;
uniform vec4 bounds = vec4(-1.0e6, -1.0e6, 1.0e6, 1.0e6);      // 底图的左上、右下（世界坐标）
uniform float fog = 1.0;                                     // 0 = 这一关没有探索，全亮

uniform vec3 c_hidden : source_color = vec3(0.043, 0.059, 0.086);
uniform vec3 c_land : source_color = vec3(0.106, 0.133, 0.180);
uniform vec3 c_green : source_color = vec3(0.098, 0.208, 0.200);
uniform vec3 c_forest : source_color = vec3(0.078, 0.180, 0.169);
uniform vec3 c_water : source_color = vec3(0.055, 0.137, 0.243);
uniform vec3 c_coast : source_color = vec3(0.255, 0.478, 0.655);
uniform vec3 c_road : source_color = vec3(0.392, 0.455, 0.565);
uniform vec3 c_low : source_color = vec3(0.149, 0.188, 0.263);
uniform vec3 c_high : source_color = vec3(0.278, 0.357, 0.494);
uniform vec3 c_line : source_color = vec3(0.459, 0.565, 0.729);
uniform vec3 c_rail : source_color = vec3(0.612, 0.545, 0.427);
uniform vec3 c_tier_low : source_color = vec3(1.0, 0.761, 0.239);
uniform vec3 c_tier_high : source_color = vec3(1.0, 0.302, 0.302);
uniform vec3 c_wave : source_color = vec3(0.549, 0.769, 1.0);

const float GAP = 3.0;       // 和 plate.py 一致
const float SPAN = 18.0;
const float LOW = 7.0;
const float LAG = 0.35;      // 一格从开始到揭完占整段的多少

varying vec2 v_world;
varying vec2 v_canvas;
varying flat float v_kind;
varying flat float v_tier;
varying flat float v_fade;      // 界面整块淡入淡出：节点的 modulate 只在顶点色里

void vertex() {
	v_world = VERTEX;
	v_canvas = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	v_kind = COLOR.r;
	v_tier = COLOR.g;
	v_fade = COLOR.a;
}

float hash(ivec2 p) {
	uvec2 q = uvec2(p) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n >> 8u) * (1.0 / 16777215.0);
}

float noise(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + ivec2(1, 0)), f.x), mix(hash(i + ivec2(0, 1)), hash(i + ivec2(1, 1)), f.x), f.y);
}

void fragment() {
	// 一个屏幕像素是几米：所有线宽和抗锯齿都按它算
	float px = max(length(dFdx(v_world)), 0.0001);
	vec2 m = fog > 0.5 ? texture(mask, (v_world - field.xy) * field.zw).rg : vec2(1.0, 0.0);
	float open = m.r;
	// 底图到头的地方也化成云边，不是一刀切
	vec2 b = min(v_world - bounds.xy, bounds.zw - v_world);
	open *= mix(1.0, clamp(min(b.x, b.y) / max(28.0, px * 9.0), 0.0, 1.0), step(0.5, fog));
	float rim = 0.0;
	if (open > 0.01 && open < 0.99) {
		// 边不走直线：格子边长 32 米，靠噪声把它揉成云边
		float n = noise(v_world * 0.045) * 0.65 + noise(v_world * 0.14) * 0.35;
		float e = open + (n - 0.5) * 0.55;
		open = smoothstep(0.42, 0.58, e);
		rim = open * (1.0 - open) * 4.0;
	}
	// 波前也揉一揉；头尾两拍不动，开始时全黑、演完正好全亮
	float a = clamp((m.g - 0.36) / 0.64, 0.0, 1.0);
	float beat = m.g;
	if (a > 0.0 && wave < 1.0) {
		beat += (noise(v_world * 0.028) * 0.7 + noise(v_world * 0.09) * 0.3 - 0.5) * 0.9 * a * (1.0 - a);
	}
	float t = clamp((wave - beat) / LAG + 1.0, 0.0, 1.0);
	float ground = smoothstep(0.0, 0.3, t);

	// 没去过的地方：近黑的底 + 128 米一格的细线，不露任何地形
	vec2 g = abs(fract(v_world / 128.0 + 0.5) - 0.5) * 128.0;
	float grid = clamp(1.1 - min(g.x, g.y) / px, 0.0, 1.0) * clamp(1.6 - px * 0.12, 0.0, 1.0);
	vec3 hidden = c_hidden + vec3(0.020, 0.028, 0.040) * grid;
	vec3 col = hidden;

	if (v_kind < 0.125) {
		// 轨道：UV.x = 沿线走了几米，UV.y = 离中线几米
		float half_w = max(1.7, px * 0.9);
		float cov = clamp((half_w - abs(UV.y)) / px + 0.5, 0.0, 1.0);
		float dash = mix(smoothstep(0.42, 0.5, abs(fract(UV.x / 14.0) - 0.5)), 0.55, clamp(px * 0.35 - 0.5, 0.0, 1.0));
		col = mix(c_rail * 0.55, c_rail, dash);
		COLOR = vec4(col, cov * open * smoothstep(0.35, 0.7, t));
	} else if (v_kind < 0.375) {
		// 分圈线：虚线压在地图上，朝里（UV.y < 0）一侧带一点渐隐的底色，看得出哪边更险
		float half_w = max(0.8, px * 0.8);
		float cov = clamp((half_w - abs(UV.y)) / px + 0.5, 0.0, 1.0);
		float step_m = max(16.0, px * 11.0);
		cov *= clamp((0.31 - abs(fract(UV.x / step_m) - 0.5)) * step_m / px + 0.5, 0.0, 1.0);
		float tint = (UV.y < 0.0 ? 1.0 : 0.0) * clamp(1.0 + UV.y / 26.0, 0.0, 1.0);
		COLOR = vec4(mix(c_tier_low, c_tier_high, v_tier), max(cov * 0.85, tint * tint * 0.20) * open * smoothstep(0.5, 0.9, t));
	} else {
		if (v_kind > 0.75) {
			vec4 s = texture(TEXTURE, UV);
			float inside = clamp(s.g * 6.0 - 0.6, 0.0, 1.0);
			float v = s.a * SPAN - LOW;
			float road = clamp((v - GAP) / px + 0.5 + min(px * 0.06, 0.25), 0.0, 1.0);
			float wall = -v - GAP;
			float built = clamp(wall / px + 0.5, 0.0, 1.0);
			float wet = (s.r - 0.5) * 16.0;
			float sea = clamp(wet / px + 0.5, 0.0, 1.0);

			vec3 land = mix(c_land, c_green, clamp(s.g * 3.0 - 1.0, 0.0, 1.0));
			land = mix(land, c_forest, clamp(s.g * 3.0 - 2.0, 0.0, 1.0));
			// 山体明暗只在离楼远的地方用（楼边上这个通道存的是楼高）
			land *= 1.0 + (s.b - 0.5) * 1.1 * clamp(1.0 + (v + 0.4) * 2.0, 0.0, 1.0);
			vec3 deep = mix(c_coast, c_water, clamp(wet / max(px * 2.2, 2.2), 0.0, 1.0));
			deep = mix(deep, c_water, 0.35 + 0.65 * clamp(wet * 0.16, 0.0, 1.0));
			land = mix(land, deep, sea);

			float lay = smoothstep(0.28, 0.62, t);
			land = mix(land, c_road * mix(1.0, 1.14, clamp((v - GAP - 4.0) * 0.4, 0.0, 1.0)), road * lay);

			// 楼：先出轮廓、再填面。缩得很小时轮廓会糊成一片，按一像素几米淡出
			float rise = smoothstep(0.5, 0.78, t);
			float fill = smoothstep(0.7, 1.0, t);
			vec3 body = mix(c_low, c_high, s.b);
			float lw = max(px * 1.15, 0.9);
			float edge = clamp((lw - wall) / px + 0.5, 0.0, 1.0) * clamp(1.7 - px * 0.38, 0.0, 1.0);
			vec3 line = mix(c_wave, mix(body, c_line, 0.45 + 0.35 * s.b), fill);
			land = mix(land, mix(mix(land, body, fill), line, edge), built * rise);

			// 揭开时扫过去的一道亮边；演完（t = 1）这项是 0
			float front = smoothstep(0.02, 0.16, t) * (1.0 - smoothstep(0.16, 0.6, t));
			land += c_wave * front * 0.42;
			col = mix(hidden, land, open * ground * inside);
			col += c_wave * rim * ground * inside * 0.07;
		}
		COLOR = vec4(col, 1.0);
	}

	COLOR.a *= v_fade;
	if (clip.z > 0.0) {
		vec2 q = abs(v_canvas - clip.xy) - clip.zw + corner;
		float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner;
		COLOR.a *= clamp(0.5 - d / max(length(dFdx(v_canvas)), 0.0001), 0.0, 1.0);
	}
}
