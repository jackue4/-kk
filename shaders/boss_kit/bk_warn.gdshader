// boss_kit：立体预警筒（「这一圈、这个高度要挨打」，横扫用）。tube 网格，UV.x 绕一圈、UV.y 下 → 上。
// 12-09 负责人嫌圆柱的效果不好看：第一版是粉色大斜条墙；第二版竖肋 + 横线，站在筒里看前后两面叠成一只鸟笼。
// 现在跟圆柱波用同一种语言：墙脚一道实心带 + 从墙脚往上蹿的一圈竖速度线（fill 0 → 1 从脚下长到顶，长满 = 打下来）+
// 顶上一道细实边（标出「飞到这上面就安全」的高度，fill 过半才亮）。竖线前后两面平行、不交叉，中间大部分镂空，不挡视线；内壁压暗一档。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

#include "res://shaders/boss_kit/bk_ih.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.95, 0.99, 1.0);
uniform vec4 ink : source_color = vec4(0.16, 0.04, 0.22, 1.0);
uniform float fill = 0.0;
uniform float ribs = 24.0;      // 一圈多少列速度线
uniform float rim = 0.05;       // 墙脚实心带的高（占总高的比例）；顶边是它的一半
uniform float t = 0.0;

varying vec3 v_out;

void vertex() {
	v_out = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float u = UV.x;
	float y = UV.y;
	bool outer = dot(v_out, VIEW) > 0.0;
	float fr = clamp(fill, 0.0, 1.0);
	float pulse = step(0.5, fract(t * 6.0));
	vec3 c;
	if (y < rim) {
		// 墙脚：墨 / 品红 / 一道白（快打下来时白道闪）
		float q = y / rim;
		c = (q < 0.18 || q > 0.84) ? ink.rgb : ((q > 0.5 && q < 0.72 && (fr < 0.7 || pulse > 0.5)) ? hot.rgb : col.rgb);
	} else if (y > 1.0 - rim * 0.5) {
		if (fr < 0.5) {
			discard;
		}
		float q = (1.0 - y) / (rim * 0.5);
		c = (q < 0.25 || q > 0.75) ? ink.rgb : (pulse > 0.5 ? hot.rgb : col.rgb);
	} else {
		float yy = (y - rim) / (1.0 - rim * 1.5);
		float cu = u * ribs * 2.0;
		int id = int(floor(cu));
		float r1 = bk_ih(id * 3 + 17);
		if (r1 > 0.62) {
			discard;
		}
		// 每列各自的长度（最长的一批长到顶）；尖头往上，列里一截截往上走的虚线
		float reach = fr * (0.45 + 0.55 * bk_ih(id * 7 + 5));
		if (yy > reach) {
			discard;
		}
		float dash = fract(yy * (3.0 + 2.0 * r1) - t * (1.8 + r1) + bk_ih(id + 41));
		if (dash > 0.68) {
			discard;
		}
		float x = abs(fract(cu) - 0.5) * 2.0;
		// 细线：人多半站在筒里，贴着镜头的那几列一宽就成了一块块粉色板子（12-09 自检截图）
		float w = 0.24 * (1.0 - 0.8 * yy / max(reach, 0.001));
		if (x > w) {
			discard;
		}
		c = x / max(w, 0.001) > 0.6 ? ink.rgb : (yy > reach - 0.04 ? hot.rgb : col.rgb);
	}
	if (!outer) {
		c = mix(c, ink.rgb, 0.4);
	}
	ALBEDO = c;
}
