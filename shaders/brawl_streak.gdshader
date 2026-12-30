// 飞遁拖光（brawl_director.gd、ba_squad.gd）。原来写在脚本的字符串里，每来一个导演都现编一份；PF-184 挪成文件，后台能先编好
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0);
void fragment() {
	float a = 1.0 - UV.y;
	a *= a;
	float w = 1.0 - abs(UV.x * 2.0 - 1.0);
	w = smoothstep(0.0, 1.0, w);
	ALBEDO = col.rgb * (0.5 + 1.6 * w * a);
	ALPHA = a * w;
}
