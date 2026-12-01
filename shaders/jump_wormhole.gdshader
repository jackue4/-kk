// 空间跳跃（2026-11-26，scripts/space_jump.gd）：主角面前撕开的空间黑洞。
// 始终朝向镜头的方面片（洞口半径 = 1 个 UV 半径 × open）：
//   外圈：旋转的云状涡旋，带几条往里卷的旋臂；
//   0.44~0.52：一道暗环（视界的影子），把洞口和外面的涡旋分开；
//   0.40~0.45：一圈亮白的洞口边；
//   0.40 以内：透明（只留一点淡光）——后面是 space_jump 的「喉管」（一节往里收的隧道），洞口里看得见光在往里流。
// 2026-11-30 用户嫌原来的黑洞「不好看」（一张平贴的亮白圆饼），改成上面这样。open 0 → 1 = 张开；solid = 吞画面时外圈变不透明。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float open = 0.0;
uniform float solid = 0.0;
uniform vec4 col_a : source_color = vec4(0.42, 0.78, 1.0, 1.0);
uniform vec4 col_core : source_color = vec4(0.92, 0.98, 1.0, 1.0);

void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sc, INV_VIEW_MATRIX[1] * sc, INV_VIEW_MATRIX[2] * sc, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) / max(open, 0.001);
	float ang = atan(p.y, p.x) / 6.2831853;
	// 涡旋坐标：角度倍数取整数（接缝两边一样），越往里拧得越紧，整体慢慢转
	float lr = log(r + 0.05);
	vec2 q = vec2(ang * 3.0 + TIME * 0.12 + 0.55 * lr, r * 1.1 - TIME * 0.25);
	float n = texture(noise_tex, q).r * 0.65 + texture(noise_tex, q * vec2(2.0, 2.0) + vec2(0.3, 0.1)).r * 0.35;
	// 三条往里卷的旋臂
	float arm = 0.5 + 0.5 * sin(ang * 6.2831853 * 3.0 + lr * 5.0 - TIME * 1.6);
	arm = smoothstep(0.35, 0.95, arm);
	float outer = (1.0 - smoothstep(0.66, 1.0, r)) * smoothstep(0.46, 0.6, r);
	float dark = smoothstep(0.43, 0.47, r) * (1.0 - smoothstep(0.52, 0.62, r));
	float rim = smoothstep(0.37, 0.415, r) * (1.0 - smoothstep(0.43, 0.47, r));
	float inner = 1.0 - smoothstep(0.0, 0.41, r);
	vec3 col = col_a.rgb * (0.35 + 0.75 * n + 0.55 * arm) * outer;
	col = mix(col, col_a.rgb * 0.05, dark * 0.9);
	col += mix(col_a.rgb, col_core.rgb, 0.6) * rim * (1.6 + 0.6 * n);
	col += col_core.rgb * inner * 0.25;
	float a = max(outer * (0.25 + 0.55 * n + 0.35 * arm), max(dark * 0.92, rim));
	a = max(a, inner * 0.12);
	// 吞画面时：洞口外面一圈铺满、不透明（洞口里还是透明，看得见喉管）
	float fill = solid * smoothstep(0.42, 0.5, r) * (1.0 - smoothstep(0.92, 1.0, r));
	col = mix(col, max(col, col_a.rgb * (0.3 + 0.5 * n)), fill);
	a = mix(a, 1.0, fill);
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0) * smoothstep(0.0, 0.05, open);
}
