// NovaFx 地面光池（贴地方片，半宽 1）：火 / 爆炸把周围地面映亮的那一摊光。纯加色，中间亮、往外软掉，带一点火光的抖动。
// 不是真灯（真灯在网页档太贵、还会改关卡的明暗）：只是把「光照到了地上」画出来，让特效和场景长在一起。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform vec4 col : source_color = vec4(1.0, 0.5, 0.12, 1.0);
uniform float k = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n = texture(nz_a, UV * 0.6 + vec2(seed, t * 0.21)).r;
	float fl = 0.82 + 0.18 * sin(t * 17.0 + seed * 30.0) * sin(t * 7.3 + seed * 11.0);
	float g = max(exp(-r * r * 4.6) - 0.01, 0.0) * (0.6 + 0.7 * n) + exp(-r * r * 16.0) * 0.4;
	ALBEDO = col.rgb * g * k * fl * 0.42;
	ALPHA = 1.0;
}
