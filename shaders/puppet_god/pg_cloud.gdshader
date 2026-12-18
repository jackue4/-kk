// 远处的积云立牌（图是 _tasks/puppet_god/paint_cloud.py 画的：R 亮暗档，A 形；2×2 图集，CUSTOM.x = 第几格）
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform vec3 a1 : source_color = vec3(1.0, 0.93, 0.84);
uniform vec3 a2 : source_color = vec3(0.98, 0.70, 0.72);
uniform vec3 a3 : source_color = vec3(0.66, 0.48, 0.84);
uniform vec3 b1 : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 b2 : source_color = vec3(0.86, 0.94, 1.0);
uniform vec3 b3 : source_color = vec3(0.62, 0.80, 1.0);
uniform float dawn = 0.0;
varying flat float v_i;
void vertex() {
	v_i = floor(INSTANCE_CUSTOM.x + 0.5);
}
void fragment() {
	vec2 uv = vec2((UV.x + mod(v_i, 2.0)) * 0.5, (UV.y + floor(v_i * 0.5)) * 0.5);
	vec4 x = texture(tex, uv);
	vec3 c = mix(mix(a3, b3, dawn), mix(a2, b2, dawn), smoothstep(0.28, 0.33, x.r));
	c = mix(c, mix(a1, b1, dawn), smoothstep(0.61, 0.66, x.r));
	ALBEDO = c;
	ALPHA = smoothstep(0.4, 0.6, x.a) * (1.0 - smoothstep(0.80, 1.0, UV.y));
}
