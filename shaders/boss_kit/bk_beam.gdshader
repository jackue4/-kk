// boss_kit：天上砸下来的光柱的芯（tube 网格，节点缩放成粗细 / 高度）。
// 原来正对镜头的一大半都是纯白，离近了满屏一块白板（12-09 负责人嫌不好看）。现在按视线和法线的夹角硬切五档：
// 墨边 → 紫 → 品红（夹往下流的紫条）→ 浅粉（夹品红条）→ 中线一道白芯；k：1 全粗 → 0 收成一根线。
// 条纹原来是斜着绕的（UV.x 也进了相位），看着像理发店的转灯；现在是一列列竖着往下冲的短划，读得出「往下砸」。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec4 core : source_color = vec4(1.0, 0.96, 0.99, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 deep : source_color = vec4(0.58, 0.28, 1.0, 1.0);
uniform vec4 ink : source_color = vec4(0.16, 0.04, 0.22, 1.0);
uniform float t = 0.0;
uniform float k = 1.0;
uniform float bands = 34.0;     // 往下流的条纹密度（整根几条）

#include "res://shaders/boss_kit/bk_ih.gdshaderinc"

void fragment() {
	float f = abs(dot(normalize(NORMAL), VIEW));
	float edge = (1.0 - k) * 0.92;
	if (f < edge) {
		discard;
	}
	float g = (f - edge) / max(1.0 - edge, 0.001);
	// x：屏幕上离柱子中线多远（0 中线 → 1 轮廓）。按 x 分档，白芯只占中间四分之一（原来按 g 分，白的占了一大半宽）
	float x = sqrt(max(1.0 - g * g, 0.0));
	int id = int(floor(UV.x * 16.0));
	float s = fract(UV.y * bands * (0.7 + 0.6 * bk_ih(id + 3)) + t * (6.0 + 3.0 * bk_ih(id + 9)) + bk_ih(id * 5 + 1));
	s = bk_ih(id * 11 + 2) < 0.6 ? s : 0.99;
	vec3 c;
	if (x > 0.94) {
		c = ink.rgb;
	} else if (x > 0.8) {
		c = deep.rgb;
	} else if (x > 0.52) {
		c = s < 0.45 ? deep.rgb : body.rgb;
	} else if (x > 0.26) {
		c = s < 0.45 ? body.rgb : mix(body.rgb, core.rgb, 0.6);
	} else {
		c = core.rgb;
	}
	ALBEDO = c;
}
