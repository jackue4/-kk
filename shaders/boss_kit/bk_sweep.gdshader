// boss_kit：回旋横扫的「刀幕」—— 一圈竖着的帘子（tube 网格，UV.x 绕一圈、UV.y 下 → 上），只画刀头后面拖着的那一截：
// 刀头一道墨线 + 白芯 + 品红，往后转成紫、帘子上下收窄成月牙、尾巴散成一根根横向的速度线（每根长短不一）。head 每帧往前推（单位：圈）。
// 第一版尾巴是整片实心帘子，转起来像一圈蛋糕外皮（12-09 截图）：现在实心的只有刀头后面一小截（k < 0.3），再往后只剩横线。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

#include "res://shaders/boss_kit/bk_ih.gdshaderinc"

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.99, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 deep : source_color = vec4(0.58, 0.28, 1.0, 1.0);
uniform vec4 ink : source_color = vec4(0.16, 0.04, 0.22, 1.0);
uniform float head = 0.0;
uniform float dirn = 1.0;       // 1 / -1：往哪边转（拖尾在刀头后面）
uniform float trail = 0.4;
uniform float t = 0.0;

varying vec3 v_out;

void vertex() {
	v_out = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float da = fract((head - UV.x) * dirn);
	if (da > trail) {
		discard;
	}
	float k = da / max(trail, 0.001);
	float y = UV.y;
	float half_h = abs(y - 0.5) * 2.0;
	if (half_h > 1.0 - k * 0.9) {
		discard;
	}
	int band = int(floor(y * 22.0));
	float cut = 0.3 + 0.7 * bk_ih(band + 5);
	float solid = 0.26 + 0.08 * bk_ih(band + 61);
	if (k > solid) {
		// 尾巴：一根根横线，粗细随刀头远近收细
		if (k > cut) {
			discard;
		}
		float ln = abs(fract(y * 22.0) - 0.5) * 2.0;
		float lw = 0.62 * (1.0 - (k - solid) / max(cut - solid, 0.001));
		if (ln > lw) {
			discard;
		}
	}
	bool outer = dot(v_out, VIEW) > 0.0;
	vec3 c;
	float edge = 1.0 - k * 0.9 - half_h;
	if (edge < 0.04 || da < 0.006) {
		c = ink.rgb;
	} else if (k < 0.05) {
		c = core.rgb;
	} else if (k < solid) {
		c = fract(y * 22.0 + k * 4.0) < 0.22 ? core.rgb : body.rgb;
	} else {
		float ln = abs(fract(y * 22.0) - 0.5) * 2.0;
		c = ln > 0.62 * (1.0 - (k - solid) / max(cut - solid, 0.001)) - 0.12 ? ink.rgb : (k < 0.55 ? body.rgb : deep.rgb);
	}
	if (!outer) {
		c = mix(c, ink.rgb, 0.35);
	}
	ALBEDO = c;
}
