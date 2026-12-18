// 涩谷远景地标（CE-01，scripts/city_ext/ce_far.gd）：不受雾、不受光的剪影材质（东京铁塔在 4 公里外，近大远小压成一个跟着镜头的天际线剪影）。
// 颜色 = 顶点色，按 haze 往地平线的颜色拉一点（空气透视），夜里整体压暗（dim）。
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_always;
uniform bool srgb_in = true;
uniform vec3 haze_col = vec3(0.86, 0.68, 0.78);
uniform float haze = 0.35;
uniform float dim = 1.0;
void fragment() {
	vec3 c = mix(COLOR.rgb, haze_col, haze) * dim;
	// 顶点色 a < 1 = 自发光（塔顶航空灯 / 夜里亮的部分），不吃 haze / dim
	c = mix(c, COLOR.rgb, 1.0 - COLOR.a);
	ALPHA = 1.0;      // 走半透明队列：排在 back_blur（电脑档的背景虚化，优先级最低）之后画，不然细塔架会被糊没
	ALBEDO = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
}
