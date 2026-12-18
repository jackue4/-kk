// SF-BOSS 渊瞳身后的虚影：一只比本体大一圈多的眼睛轮廓，半透明，慢慢呼吸；蓄大招时张开、往外刺。压迫感主要靠它把五十米的晶框撑成一百多米的剪影。
// 正对镜头的面片，画在本体后面（深度测试照常：本体挡得住它）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform float k = 1.0;
uniform float open = 0.5;
uniform float rage = 0.0;
uniform float t = 0.0;
uniform vec3 c_vio : source_color = vec3(0.36, 0.28, 1.0);
uniform vec3 c_mag : source_color = vec3(1.0, 0.20, 0.72);

void vertex() {
	float sc = length(MODEL_MATRIX[0].xyz);
	vec4 c = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	c.xy += VERTEX.xy * sc;
	POSITION = PROJECTION_MATRIX * c;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float an = atan(p.y, p.x) / 6.2831853;
	float fade = smoothstep(1.0, 0.62, r);
	float h = (1.0 - pow(min(abs(p.x) / 0.95, 1.0), 1.8)) * mix(0.16, 0.62, open);
	float e = h - abs(p.y);
	float n1 = texture(nz_a, vec2(an * 2.0, r * 0.6 - t * 0.05)).r;
	float n2 = texture(nz_b, vec2(r * 0.35 - t * 0.09, an * 9.0)).r;
	// 墨：眼里一片往外散的暗
	float ink = smoothstep(-0.05, 0.3, e + (n1 - 0.5) * 0.3) * fade;
	// 眼睑两道光丝，被噪声咬断
	float ln = exp(-abs(e + (n1 - 0.5) * 0.06) * 55.0) * smoothstep(0.25, 0.6, n2);
	// 往外刺的芒
	float ray = pow(max(n2 * 1.25 - 0.3, 0.0), 4.0) * smoothstep(0.25, 0.5, r) * fade;
	vec3 vm = mix(c_vio, c_mag, clamp(rage * 0.8 + n1 * 0.4 - 0.15, 0.0, 1.0));
	vec3 col = vm * (ln * 1.0 + ray * (0.8 + 1.4 * open)) * fade;
	col += vec3(0.03, 0.015, 0.09) * ink;
	ALBEDO = col * k;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ink *= 0.6;          // 网页档按显示值混，同样的数看着更黑
#endif
	ALPHA = clamp(ink * 0.72, 0.0, 1.0) * k;
}
