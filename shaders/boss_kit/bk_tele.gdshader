// boss_kit（原涩谷 Boss）「晶渊巨像」的地面预警（scripts/boss_kit/bk_fx.gd）：平放的方片，UV 0~1。
// 照 Relink 视频里的预警圈改成漫画硬边：外沿一圈亮色实边 + 一道墨线，里面从圆心往外「填满」的部分是斜向排线（实线，线缝之间直接镂空，不做半透明），
// 填满的前沿一道白线；fill = 1 那一刻就是砸下来的时刻。kind：0 圆盘预警、1 影子（压城：墨色排线 + 粉边，越来越密）、2 只画圈（空中的界环高度提示）。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 col : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 ink : source_color = vec4(0.16, 0.04, 0.22, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.95, 0.98, 1.0);
uniform float fill = 0.0;
uniform float kind = 0.0;
uniform float t = 0.0;
uniform float hatch = 14.0;      // 排线密度（整片里几条）
uniform float rim_w = 0.07;      // 外沿亮边宽（半径的比例）

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) * 1.04;  // 方片比圈大 4%，留给外面那道墨线
	if (r > 1.04) {
		discard;
	}
	float pulse = 0.5 + 0.5 * sin(t * 14.0);
	vec3 c;
	if (r > 1.0) {
		c = ink.rgb;                                   // 最外一道墨线
	} else if (r > 1.0 - rim_w) {
		c = mix(col.rgb, hot.rgb, 0.25 * pulse);       // 亮边（一呼一吸，不闪屏）
	} else if (r > 1.0 - rim_w - 0.025) {
		c = ink.rgb;                                   // 亮边里侧再一道细墨线
	} else {
		if (kind > 1.5) {
			discard;                                   // 只画圈
		}
		float f = clamp(fill, 0.0, 1.0);
		if (abs(r - f) < 0.022 && f > 0.02) {
			c = hot.rgb;                               // 填满的前沿
		} else if (r < f) {
			float d = kind > 0.5 ? (0.42 + 0.3 * f) : 0.38;      // 影子越压越密
			float s = fract((p.x + p.y) * hatch * 0.5 + t * 0.6);
			if (s > d) {
				discard;
			}
			c = kind > 0.5 ? mix(ink.rgb, col.rgb, 0.18) : mix(col.rgb, ink.rgb, 0.18);
		} else {
			// 还没填到的地方：稀疏的小点，看得出整个范围
			vec2 g = fract(p * hatch * 0.5) - 0.5;
			if (length(g) > 0.09) {
				discard;
			}
			c = col.rgb;
		}
	}
	ALBEDO = c;
}
