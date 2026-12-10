// boss_kit：圆柱波贴地的那一圈（墙脚下的白光 + 品红 + 焦痕 + 放射裂纹 + 锯齿内沿），跟着墙往外走。
// 让波「站在地上」：没有它，墙底和街面之间没有接触，看起来像飘着的一道带子。平放的方片（UV 0~1），节点缩放到波的半径。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/boss_kit/bk_ih.gdshaderinc"

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.99, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 deep : source_color = vec4(0.58, 0.28, 1.0, 1.0);
uniform vec4 ink : source_color = vec4(0.16, 0.04, 0.22, 1.0);
uniform float band = 0.1;       // 环带宽（半径的比例）
uniform float life = 1.0;
uniform float teeth = 40.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	if (d > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x) / 6.2831853 + 0.5;
	// 内沿是一圈往里扎的尖齿（原来是一格格随机长短的方块，远看像柱状图）
	float fa = fract(a * teeth);
	float tri = 1.0 - abs(fa - 0.5) * 2.0;
	float j = bk_ih(int(floor(a * teeth)) + 31);
	float inner = 1.0 - band * (0.5 + 0.9 * tri * (0.35 + 0.65 * j)) * (0.3 + 0.7 * life);
	if (d < inner) {
		discard;
	}
	float k = (d - inner) / max(1.0 - inner, 0.0001);
	vec3 c;
	if (k > 0.86) {
		c = core.rgb;
	} else if (k > 0.6) {
		c = body.rgb;
	} else if (k > 0.14) {
		c = mix(deep.rgb, ink.rgb, 0.45);
		if (abs(fa - 0.5) < 0.04) {
			c = ink.rgb;
		}
	} else {
		c = ink.rgb;
	}
	ALBEDO = c;
}
