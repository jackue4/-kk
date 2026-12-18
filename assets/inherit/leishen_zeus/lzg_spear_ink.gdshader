// 雷矛的墨线（lzg_spear 的 next_pass）：沿法线往外胀一点、只画背面。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform vec4 b_ink : source_color = vec4(0.03, 0.022, 0.11, 1.0);
uniform vec4 g_ink : source_color = vec4(0.11, 0.02, 0.03, 1.0);
uniform float wid = 0.0085;
varying flat vec4 cd;

void vertex() {
	cd = INSTANCE_CUSTOM;
	VERTEX += NORMAL * wid;
}

void fragment() {
	if (UV.x > cd.r * 1.14) {
		discard;
	}
	ALBEDO = mix(b_ink.rgb, g_ink.rgb, cd.a);
}
