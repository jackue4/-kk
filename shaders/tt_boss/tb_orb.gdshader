// TB-01「烛阴」的火球 / 流星（球网格，scripts/tt_boss/tb_fx.gd）：按视线和法线的夹角硬切四档（墨边 → 赤 → 金 → 白芯），
// 噪声把档线搅成火舌的样子、最外一圈按噪声镂空（轮廓是毛的，不是一个光滑的球）。k：1 整颗 → 0 烧没（从外往里镂空）。
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 core : source_color = vec4(1.0, 0.97, 0.82, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.72, 0.18, 1.0);
uniform vec4 deep : source_color = vec4(0.95, 0.24, 0.08, 1.0);
uniform vec4 ink : source_color = vec4(0.26, 0.03, 0.1, 1.0);
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float k = 1.0;
uniform float hot = 0.0;        // 0 普通 → 1 白芯占到一大半（蓄满 / 快炸了）
uniform float flow = 1.0;       // 火舌往后（-V）流多快

void fragment() {
	float f = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float n = texture(noise_tex, UV * vec2(2.0, 1.0) + vec2(seed + t * 0.13, t * 0.55 * flow)).r;
	float n2 = texture(noise_tex, UV * vec2(4.0, 2.0) + vec2(seed * 3.1 - t * 0.21, t * 0.9 * flow)).b;
	float x = f + (n - 0.5) * 0.42 + (n2 - 0.5) * 0.16;
	float cut = 0.2 + (1.0 - k) * 0.9;
	if (x < cut) {
		discard;
	}
	float y = (x - cut) / max(1.0 - cut, 0.001) + hot * 0.3;
	vec3 c;
	if (y < 0.14) {
		c = ink.rgb;
	} else if (y < 0.36) {
		c = deep.rgb;
	} else if (y < 0.62) {
		c = body.rgb;
	} else {
		c = core.rgb;
	}
	ALBEDO = c;
}
