shader_type spatial;
// 2026-11-27 上古传承：地上传承材料 / 碎片（图标掉落，raid_pickup._build_inh）脚下那一圈法阵光。
// 照抄 mob_ring.gdshader（那份是精英 / Boss / 别的掉落共用的，别人在用，不动它），只多一个 fog_disabled：
// 兼容渲染器（手机 / 网页）里加色面片吃雾，雾色整块叠上去，亮地面上看得出一块淡淡的方片。
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.2);
uniform float power = 1.0;
uniform float spokes = 6.0;   // 内圈断成几段（0 = 不画内圈：传承材料用整圈，碎片用断成 8 段的）

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float ring = smoothstep(0.07, 0.0, abs(r - 0.86));
	float inner = smoothstep(0.035, 0.0, abs(r - 0.62)) * step(0.0, sin(a * spokes + TIME * 1.4)) * step(0.5, spokes);
	float fill = (1.0 - smoothstep(0.0, 0.9, r)) * 0.22;
	float k = (ring + inner * 0.8 + fill) * step(r, 1.0) * (0.85 + 0.15 * sin(TIME * 2.2));
	ALBEDO = tint * k * power;
}
