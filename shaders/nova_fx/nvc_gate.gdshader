// NovaComic 菱形雷印（nvc.gd gate）：落点立起来的一道菱形门 —— 两层硬边的菱形框（白，按朝向分亮面 / 淡紫暗面 = 画出来的厚度）、
// 里面一片品红紫的平涂 + 一颗四角星 + 细十字；grow 0 → 1 弹开（带一点过冲由脚本给）；
// dis 0 → 1 材质消融：先一格格从白变成墨（框「熄」了），再一格格掉光，里面的紫最后化成一片薄雾散掉。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float t = 0.0;
uniform float seed = 0.0;
uniform float grow = 1.0;
uniform float dis = 0.0;

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0) / max(grow, 0.02);
	float d = abs(p.x) + abs(p.y);
	float tk = nc_tick(t);
	// 两层框
	float f1 = nc_cut(d, 0.80, 0.006) * (1.0 - nc_cut(d, 0.98, 0.006));
	float f2 = nc_cut(d, 0.55, 0.006) * (1.0 - nc_cut(d, 0.655, 0.006));
	float inner = 1.0 - nc_cut(d, 0.52, 0.006);
	// 框的明暗：左上两条边受光（白），右下两条边背光（淡紫）；每条框靠里的一半再暗一档 = 斜面
	float lit = nc_cut(p.y - p.x * 0.35, 0.0, 0.01);
	float bev1 = nc_cut(d, 0.885, 0.006);
	float bev2 = nc_cut(d, 0.60, 0.006);
	vec3 fc = mix(c_shade.rgb, c_white.rgb, lit);
	vec3 col1 = mix(mix(fc, c_light.rgb, 0.55), fc, bev1);
	vec3 col2 = mix(mix(fc, c_light.rgb, 0.55), fc, bev2);
	// 里面：品红紫平涂，三档
	vec3 vio = mix(c_deep.rgb, c_acc.rgb, 0.42);
	vec3 ic = mix(vio, mix(c_acc.rgb, c_white.rgb, 0.25), nc_cut(0.30 + (texture(nz_a, UV * 1.4 + vec2(seed, tk * 0.2)).r - 0.5) * 0.25, d, 0.01));
	ic = mix(ic, mix(c_deep.rgb, c_ink.rgb, 0.4), nc_cut(d, 0.44, 0.008));
	float sv = nc_star4(p, vec2(0.30, 0.30) * (0.85 + 0.15 * nc_hash(floor(t * fps * 0.5))));
	float star = 1.0 - nc_cut(sv, 1.0, 0.03);
	float cross = max((1.0 - nc_cut(abs(p.x), 0.008, 0.004)) * step(abs(p.y), 0.5), (1.0 - nc_cut(abs(p.y), 0.008, 0.004)) * step(abs(p.x), 0.5)) * inner;
	float dots = nc_cut(texture(nz_b, UV * 1.7 + vec2(seed, t * 0.05)).a, 0.74, 0.03) * inner;
	ic = mix(ic, c_white.rgb, max(star, max(cross, dots)));
	vec3 col = ic;
	float a = inner * 0.84;
	a = max(a, max(star, cross) * inner);
	col = mix(col, col2, f2);
	a = max(a, f2);
	col = mix(col, col1, f1);
	a = max(a, f1);
	// 框外一圈亮线
	float lip = nc_cut(d, 0.98, 0.006) * (1.0 - nc_cut(d, 1.0, 0.006));
	col = mix(col, c_light.rgb, lip);
	a = max(a, lip);
	// 消融
	vec2 cg = UV * 30.0;
	vec2 cell = floor(cg);
	vec2 cf = abs(fract(cg) - 0.5);
	float ch = nc_hash2(cell + seed * 7.0);
	float cn = texture(nz_a, cell * 0.021 + seed).r;
	float frame = max(f1, max(f2, lip));
	float dark = step(ch * 0.6 + cn * 0.4, dis * 3.2);
	col = mix(col, mix(c_ink.rgb, c_deep.rgb, 0.3 * ch), dark * frame);
	float dv = ch * 0.4 + cn * 0.6 + (1.0 - d) * 0.25 * frame;
	float gone = step(dv, (dis - 0.22) * 1.75);
	float sq = step(max(cf.x, cf.y), mix(0.5, 0.30, smoothstep(0.2, 0.7, dis)));
	a *= mix(1.0, (1.0 - gone) * sq, frame);
	// 里面的紫：变淡、变成一片雾
	float haze = 1.0 - smoothstep(0.25, 0.95, dis);
	float hz = nc_cut(texture(nz_a, UV * 1.1 + vec2(0.0, -t * 0.08)).r + haze * 0.9, 0.75, 0.2);
	a *= mix(haze * hz, 1.0, frame);
	col = mix(col, mix(c_deep.rgb, c_acc.rgb, 0.3), (1.0 - frame) * smoothstep(0.1, 0.5, dis) * 0.6);
	vec3 add = c_acc.rgb * exp(-max(d - 1.0, 0.0) * 7.0) * 0.3 * step(1.0, d) * (1.0 - smoothstep(0.0, 0.4, dis));
	ALBEDO = col * a + add * (1.0 - a);
	ALPHA = a;
}
