// 龙焰在地上烧出来的痕（2026-11-26，scripts/heroes/dragon_breath.gd / dragon_fx.gd）：平躺在地面上的一张面片（MultiMesh 一个实例一块）。
// 一块焦黑的斑（边缘按噪声撕开）+ 里面几道还在发光的裂纹 / 余烬（龙焰的颜色）；余烬先冷掉，焦痕随后淡掉 —— 整块约 1.3 秒没（用户：碎块停一秒多就该消失）。
//   INSTANCE_CUSTOM：x = 年纪 0 → 1，y = 种子，z = 余烬多亮（0 ~ 1），w = 透明度。
// 不读屏幕，噪声查烘好的 cine_noise。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_glow : source_color = vec4(0.5, 0.92, 1.0, 1.0);    // 余烬亮处
uniform vec4 col_hot : source_color = vec4(0.1, 0.4, 1.0, 1.0);      // 余烬暗处
uniform vec4 col_char : source_color = vec4(0.05, 0.05, 0.08, 1.0);  // 焦痕
uniform float alpha = 1.0;

varying vec4 v_c;

void vertex() {
	v_c = INSTANCE_CUSTOM;
}

void fragment() {
	float age = v_c.x;
	float sd = v_c.y;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n = texture(noise_tex, UV * 0.5 + vec2(sd * 6.1, sd * 2.7)).r;
	float n2 = texture(noise_tex, UV * 1.4 + vec2(sd * 3.3, sd * 8.9)).b;
	float blob = (1.0 - r) + (n - 0.5) * 0.9;
	float m = smoothstep(0.05, 0.25, blob);
	// 裂纹：噪声的等值线（一道道细缝），靠近中心的更亮
	float cr = 1.0 - smoothstep(0.0, 0.06, abs(n2 - 0.5));
	float ember = cr * smoothstep(0.15, 0.55, blob) * v_c.z * (1.0 - smoothstep(0.0, 0.55, age));
	float core = smoothstep(0.45, 0.9, blob) * v_c.z * (1.0 - smoothstep(0.0, 0.3, age));
	vec3 col = col_char.rgb * (0.55 + 0.5 * n);
	col = mix(col, col_hot.rgb, clamp(ember * 1.4 + core * 0.6, 0.0, 1.0));
	col = mix(col, col_glow.rgb, clamp(ember * smoothstep(0.3, 1.0, v_c.z) + core * 0.8, 0.0, 1.0) * 0.8);
	float a = m * (0.92 * (1.0 - smoothstep(0.5, 1.0, age))) + max(ember, core) * 0.4;
	ALBEDO = col;
	ALPHA = clamp(a * v_c.w * alpha, 0.0, 1.0);
}
