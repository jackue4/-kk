// 万仙乱斗（2026-12-03，scripts/brawl/brawl_gate.gd）：主城青龙擂外悬着的那个黑洞（入口），斗法场里身后那个（回主城）。
// 和空间跳跃的黑洞（jump_wormhole）同一路画法：始终朝向镜头的面片；不同的是洞心是真正的黑（视界），外面一圈亮的光子环 + 旋转的吸积盘。
//   0.345 以内：纯黑（不透明）· 0.33 ~ 0.40：光子环 · 0.40 ~ 1.0：吸积盘（内金外紫，带往里卷的旋臂）· 再外一圈淡淡的晕
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec4 col_a : source_color = vec4(0.55, 0.42, 1.0, 1.0);
uniform vec4 col_b : source_color = vec4(1.0, 0.78, 0.48, 1.0);
uniform float k = 1.0;
uniform float spin = 1.0;

void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sc, INV_VIEW_MATRIX[1] * sc, INV_VIEW_MATRIX[2] * sc, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x) / 6.2831853;
	float lr = log(r + 0.05);
	float tt = TIME * spin;
	vec2 q = vec2(ang * 3.0 + tt * 0.1 + 0.6 * lr, r * 1.2 - tt * 0.3);
	float n = texture(noise_tex, q).r * 0.65 + texture(noise_tex, q * 2.0 + vec2(0.3, 0.1)).r * 0.35;
	float arm = smoothstep(0.35, 0.95, 0.5 + 0.5 * sin(ang * 6.2831853 * 2.0 + lr * 6.0 - tt * 1.3));
	float disk = smoothstep(0.37, 0.46, r) * (1.0 - smoothstep(0.62, 1.0, r));
	vec3 dc = mix(col_b.rgb, col_a.rgb, smoothstep(0.42, 0.85, r));
	vec3 col = dc * (0.3 + 0.95 * n + 0.6 * arm) * disk;
	float a = disk * (0.32 + 0.6 * n + 0.4 * arm);
	float ring = smoothstep(0.33, 0.36, r) * (1.0 - smoothstep(0.37, 0.405, r));
	col += mix(col_b.rgb, vec3(1.0), 0.6) * ring * 2.4;
	a = max(a, ring);
	float core = 1.0 - smoothstep(0.32, 0.345, r);
	col = mix(col, vec3(0.0), core);
	a = max(a, core);
	float haze = (1.0 - smoothstep(0.55, 1.0, r)) * 0.22;
	col += col_a.rgb * haze * (1.0 - disk);
	a = max(a, haze * 0.6);
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0) * k;
}
