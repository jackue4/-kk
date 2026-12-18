// TB-01 地上烧着的火（平面片，贴地）：硬边四档的火舌图案，噪声一直往一个方向流；k：1 烧得旺 → 0 熄（从边上往里缩）。
// shape 0 = 圆（UV 中心往外）、1 = 长条（UV.x 沿条、两头收圆）。站在上面会挨烧（判定在 tb_boss.gd）。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 core : source_color = vec4(1.0, 0.97, 0.82, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.72, 0.18, 1.0);
uniform vec4 deep : source_color = vec4(0.95, 0.24, 0.08, 1.0);
uniform vec4 ink : source_color = vec4(0.2, 0.03, 0.08, 1.0);
uniform float t = 0.0;
uniform float k = 1.0;
uniform float shape = 0.0;
uniform float aspect = 1.0;     // 长条：长 / 宽
uniform float seed = 0.0;
uniform float cells = 3.0;      // 噪声铺几遍

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r;
	vec2 nuv;
	if (shape > 0.5) {
		float ax = max(abs(p.x) * aspect - (aspect - 1.0), 0.0);
		r = length(vec2(ax, p.y));
		nuv = vec2(UV.x * aspect, UV.y) * cells * 0.5;
	} else {
		r = length(p);
		nuv = UV * cells;
	}
	if (r > 1.0) {
		discard;
	}
	float n = texture(noise_tex, nuv * 0.5 + vec2(seed, seed * 1.7 - t * 0.22)).r;
	float n2 = texture(noise_tex, nuv * 1.1 + vec2(seed * 2.3 + t * 0.05, -t * 0.4)).b;
	float x = (1.0 - r) * 0.9 + (n - 0.5) * 0.75 + (n2 - 0.5) * 0.3 + (k - 1.0) * 0.8;
	if (x < 0.16) {
		discard;
	}
	vec3 c;
	if (x < 0.22) {
		c = ink.rgb;
	} else if (x < 0.4) {
		c = deep.rgb;
	} else if (x < 0.66) {
		c = body.rgb;
	} else {
		c = core.rgb;
	}
	ALBEDO = c;
}
