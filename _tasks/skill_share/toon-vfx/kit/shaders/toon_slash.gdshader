// 新月刀光 / 剑气 / 爪痕弧 / 尾扫弧。
// 网格：一片新月（ToonFx.crescent）。UV.x 沿弧 0→1（1 = 刀尖去的那头），UV.y 0 = 内缘 … 1 = 外缘（刃）。
// 三层色：外缘一道白热刃线 col_edge → 刀身 col_body → 内侧压暗 col_dark；刀身上顺着弧飞的碎丝，内缘撕成一缕缕；
// 最外再勾一道深色边（ink）—— 白地 / 亮天空上也读得出形状（只有细白弧叠在白地上 = 看不见）。
// blend_mix，不叠加发光：是「刀光」不是光团。age 0→1 = 生→散（内缘先碎、整片再淡）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 col_edge : source_color = vec4(1.0);
uniform vec4 col_body : source_color = vec4(0.45, 0.85, 1.0, 1.0);
uniform vec4 col_dark : source_color = vec4(0.05, 0.12, 0.3, 1.0);
uniform float alpha = 1.0;
uniform float age = 0.0;
uniform float flow = 3.0;       // 碎丝沿弧飞多快
uniform float seed = 0.0;
uniform float ink = 0.6;        // 勾边多重（0 = 不勾）

float hash(float n) {
	return fract(sin(n * 91.7 + seed * 13.1) * 43758.5453);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float ends = smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.92, 1.0, u));
	float band = floor(v * 14.0);
	float h = hash(band);
	float run = fract(u * (1.2 + 1.6 * h) + h * 7.0 - TIME * flow * (0.5 + h));
	float dash = smoothstep(0.0, 0.08, run) * (1.0 - smoothstep(0.45 + 0.4 * hash(band + 3.0), 0.9, run));
	float tear = 0.22 + 0.5 * age;
	float solid = smoothstep(tear, tear + 0.3, v);
	float body = max(solid, dash * smoothstep(tear - 0.25, tear + 0.1, v) * 0.85);
	float edge = smoothstep(0.76, 0.86, v) * (1.0 - smoothstep(0.93, 0.97, v));
	float rim = smoothstep(0.93, 0.97, v);
	vec3 col = mix(col_dark.rgb, col_body.rgb, smoothstep(0.3, 0.7, v) * (0.75 + 0.25 * dash));
	col = mix(col, col_edge.rgb, edge);
	col = mix(col, col_dark.rgb * 0.5, rim);
	float a = max(body * mix(0.55, 0.95, smoothstep(0.2, 0.8, v)), edge);
	a = mix(a, a * ink, rim);
	a *= ends * (1.0 - smoothstep(0.55, 1.0, age));
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
