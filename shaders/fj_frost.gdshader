// 法诀 · 地上的霜（玄冰锥落点 / 驻留的冰刺阵脚下）：一张平躺的方片。
// 边缘是一圈参差的冰晶尖（按角度拼的尖刺 + 烘好的噪声），里面是从中心放射出去的霜纹；grow 从中心往外长，fade 退。
// blend_mix：白霜 + 冰蓝 + 一圈深蓝的边，草地 / 沙地 / 白石板上都看得出一块「冻住了」。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 col_hi : source_color = vec4(0.93, 1.0, 1.0, 1.0);
uniform vec4 col_body : source_color = vec4(0.42, 0.86, 1.0, 1.0);
uniform vec4 col_deep : source_color = vec4(0.04, 0.16, 0.42, 1.0);
uniform float grow = 1.0;
uniform float fade = 1.0;
uniform float seed = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float af = a / TAU + 0.5;
	float n1 = texture(noise_tex, vec2(af * 2.0 + seed, 0.31 + seed * 0.37)).g;
	float n2 = texture(noise_tex, p * 0.9 + vec2(seed * 1.7, seed)).r;

	// 参差的外沿：大尖 + 小尖
	float sp1 = pow(abs(sin(a * 5.0 + seed * 3.0 + n1 * 2.0)), 3.0);
	float sp2 = pow(abs(sin(a * 13.0 - seed * 5.0)), 6.0);
	float edge = (0.62 + 0.26 * sp1 + 0.1 * sp2 + (n1 - 0.5) * 0.12) * clamp(grow, 0.0, 1.0);
	float aa = max(fwidth(r) * 1.5, 0.006);
	float body = 1.0 - smoothstep(edge - aa, edge, r);
	float rim = body * smoothstep(edge - 0.07, edge - 0.01, r);

	// 放射霜纹
	float ray = pow(abs(sin(a * 21.0 + n2 * 5.0 + seed * 7.0)), 10.0) * smoothstep(0.08, 0.5, r);
	float crack = smoothstep(0.62, 0.7, n2) * 0.6;
	float inner = clamp(0.35 + ray * 0.6 + crack + (1.0 - r / max(edge, 0.01)) * 0.25, 0.0, 1.0);

	vec3 col = mix(col_body.rgb, col_hi.rgb, inner);
	col = mix(col, col_deep.rgb, rim * 0.85);
	float al = body * (0.5 + 0.4 * inner + rim * 0.5);
	ALBEDO = col;
	ALPHA = clamp(al * fade, 0.0, 1.0);
}
