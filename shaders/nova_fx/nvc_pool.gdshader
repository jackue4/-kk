// NovaComic 地上的墨池（nvc.gd pool）：飞矛掠过 / 落点地面上一滩深蓝的墨，里面是手画的青色湍流线（噪声等值线）和几粒白点，边上一道亮线。
// 贴地的平面。grow 0 → 1 摊开；dis 0 → 1 按方格消融。stretch：沿 U 拉长（飞过的那一道）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float t = 0.0;
uniform float seed = 0.0;
uniform float grow = 1.0;
uniform float dis = 0.0;
uniform float stretch = 1.0;
uniform float opac = 0.86;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float tk = nc_tick(t);
	vec2 nu = vec2(UV.x * stretch, UV.y);
	float n = texture(nz_a, nu * 0.9 + seed).r;
	float n2 = texture(nz_a, nu * 2.3 + seed * 1.7).b;
	float d = length(p);
	float shape = (1.0 - d) + (n - 0.5) * 0.75 + (n2 - 0.5) * 0.3;
	float th = mix(1.05, 0.30, clamp(grow, 0.0, 1.0));
	float body = nc_cut(shape, th, 0.008);
	float lip = body * (1.0 - nc_cut(shape, th + 0.03, 0.008));
	vec3 col = mix(c_ink.rgb, c_deep.rgb, 0.35);
	col = mix(col, c_deep.rgb, nc_cut(shape, th + 0.22, 0.01));
	col = mix(col, mix(c_deep.rgb, c_body.rgb, 0.45), nc_cut(shape, th + 0.42, 0.01));
	// 湍流线：噪声等值线，一拍二地换一点位置，断断续续
	float f = texture(nz_a, nu * 1.6 + vec2(t * 0.07, seed)).r * 0.6 + texture(nz_b, nu * 1.1 + vec2(seed, tk * 0.11)).b * 0.4;
	float iso = abs(fract(f * 5.0) - 0.5);
	float brk = nc_cut(texture(nz_a, nu * 3.1 + vec2(tk * 0.3, 0.0)).g, 0.46, 0.02);
	float lines = (1.0 - nc_cut(iso, 0.07, 0.012)) * brk * nc_cut(shape, th + 0.08, 0.02);
	col = mix(col, c_body.rgb, lines);
	col = mix(col, c_light.rgb, lines * nc_cut(f, 0.5, 0.02));
	float dots = nc_cut(texture(nz_b, nu * 2.0 + vec2(seed, floor(t * fps * 0.5) * 0.37)).a, 0.72, 0.03) * nc_cut(shape, th + 0.1, 0.02);
	col = mix(col, c_white.rgb, dots);
	col = mix(col, c_light.rgb, lip);
	float a = body * mix(opac, 1.0, max(max(lines, dots), lip));
	// 方格消融
	vec2 cg = UV * vec2(stretch, 1.0) * 26.0;
	float dv = nc_hash2(floor(cg) + seed * 13.0) * 0.5 + n * 0.5;
	float gone = step(dv, dis * 1.4 - 0.2);
	float pre = step(dv, dis * 1.4 - 0.08) * (1.0 - gone);
	vec2 cf = abs(fract(cg) - 0.5);
	col = mix(col, c_ink.rgb, pre);
	a *= (1.0 - gone) * mix(1.0, step(max(cf.x, cf.y), 0.36), pre);
	ALBEDO = col * a;
	ALPHA = a;
}
