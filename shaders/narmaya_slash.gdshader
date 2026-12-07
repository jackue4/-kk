// 剑武器的斩击刀光（scripts/narmaya_slash.gd）：照搬「娜露梅_斩击重建核对版」的 source.gdshader，
// 加了 tint（按剑的品质 / 觉醒重新上色：保留贴图明暗，色相换成 tint），改成 unshaded，网页的兼容渲染器另做一次 sRGB 换算。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// 原贴图是线性的（DDS BC1/BC3），采样不做 sRGB 换算
uniform sampler2D color_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_texture : filter_linear_mipmap, repeat_enable;
uniform bool use_mask = false;
uniform vec4 particle_color = vec4(1.0);
uniform float brightness = 1.0;
uniform float effect_frame = 0.0;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_velocity = vec2(0.0);
uniform vec2 uv_offset = vec2(0.0);
uniform vec2 mask_scale = vec2(1.0);
uniform vec2 mask_velocity = vec2(0.0);
uniform vec2 mask_offset = vec2(0.0);
uniform vec4 tint = vec4(1.0);
uniform float tint_k = 0.0;

void vertex() {
	// 原网格绕 (-0.5,-0.5,0) 摆，挪回原点
	VERTEX.xy += vec2(0.5);
}

void fragment() {
	vec2 uv = UV * uv_scale + uv_offset + uv_velocity * effect_frame;
	vec4 tex = texture(color_texture, uv);
	if (tex.a < 0.02) {
		discard;
	}
	float alpha = tex.a * particle_color.a * COLOR.a;
	if (use_mask) {
		vec4 mask = texture(mask_texture, UV * mask_scale + mask_offset + mask_velocity * effect_frame);
		alpha *= mask.a;
		tex.rgb *= mask.rgb;
	}
	vec3 rad = tex.rgb * particle_color.rgb * COLOR.rgb * brightness;
	// 重新上色：色相换成 tint；过曝的亮芯压一压（原包亮芯 >1，叠加混合下会糊成一大片白），只留一点白
	float lum = max(rad.r, max(rad.g, rad.b));
	vec3 re = tint.rgb * min(lum, 1.0) * 1.15 + vec3(max(lum - 1.0, 0.0) * 0.3);
	rad = mix(rad, re, tint_k);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// 网页：引擎把 ALBEDO 当 sRGB。只按亮度做一次 gamma（逐通道 pow 会把赤红洗成粉白）
	float l2 = max(rad.r, max(rad.g, rad.b));
	rad *= l2 > 1e-4 ? pow(l2, 1.0 / 2.2) / l2 : 0.0;
#endif
	ALBEDO = rad;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
