// 朱砂霹雳弹（2026-12-02，scripts/inherit/zhusha_pilidan/zp_fx.gd）的倒计时圈 / 预警圈 / 引信火星。一个着色器按 mode 画三样：
//   mode 0 圈：墨色外缘 + 朱砂环 + 亮芯线；progress 0 → 1 = 引信烧掉了多少（烧掉的那段弧变暗、剩下的亮），fill = 圈里淡淡的一层底色
//   mode 1 火星：中心白芯 → 焰色 → 透明的软光点（引信头、雷珠上的光）
// billboard = true：朝镜头（挂在弹 / 雷外面的倒计时圈、火星）；false：平躺在地上（PlaneMesh，落点 / 自爆范围的预警圈，半径 = 判定半径）。
// 不读屏幕、不采噪声：手机档便宜。颜色都是 source_color（兼容渲染器不手写 gamma）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform bool billboard = false;
uniform vec4 col_core : source_color = vec4(1.0, 0.9, 0.62, 1.0);
uniform vec4 col_body : source_color = vec4(0.92, 0.2, 0.08, 1.0);
uniform vec4 col_ink : source_color = vec4(0.1, 0.0, 0.0, 1.0);
uniform float width = 0.16;        // 环宽（占半径的比例）
uniform float progress = 0.0;      // 引信烧掉的比例（0 满圈 … 1 烧完）
uniform float fill = 0.12;         // 圈里底色
uniform float alpha = 1.0;
uniform float blink = 0.0;         // 一闪（脚本每帧给）：环整体提亮

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
				vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	vec3 col = col_body.rgb;
	float a = 0.0;
	if (mode == 1) {
		// 软光点：白芯 → 焰色 → 淡掉；外缘一圈很淡的墨（亮地上也看得出是个点）
		float core = 1.0 - smoothstep(0.0, 0.32, r);
		float glow = 1.0 - smoothstep(0.15, 0.95, r);
		col = mix(col_body.rgb, col_core.rgb, core);
		a = max(core, glow * glow * 0.85);
		float ink = smoothstep(0.7, 0.86, r) * (1.0 - smoothstep(0.86, 1.0, r));
		col = mix(col, col_ink.rgb, ink * 0.5 * (1.0 - core));
		a = max(a, ink * 0.35);
	} else {
		float w = max(width, 0.02);
		float r0 = 1.0 - w;
		float band = smoothstep(r0 - 0.02, r0 + 0.01, r) * (1.0 - smoothstep(0.985, 1.0, r));
		// 外缘、内缘各一道墨线（白格子地上靠它读出圈）
		float ink_o = smoothstep(1.0 - w * 0.32, 1.0 - w * 0.22, r);
		float ink_i = 1.0 - smoothstep(r0 + w * 0.12, r0 + w * 0.22, r);
		// 剩下的弧（从正上方顺时针烧掉）
		float ang = atan(p.x, p.y) / 6.2831853 + 0.5;
		float left = step(progress, ang);
		float mid = 1.0 - abs((r - (r0 + w * 0.5)) / (w * 0.5));
		vec3 lit = mix(col_body.rgb, col_core.rgb, clamp(mid * mid * (0.6 + 0.6 * blink), 0.0, 1.0));
		vec3 dim = mix(col_ink.rgb, col_body.rgb, 0.35);
		col = mix(dim, lit, left);
		col = mix(col, col_ink.rgb, max(ink_o, ink_i) * band);
		a = band * mix(0.55, 1.0, left);
		// 圈里一层淡底色（越烧越实一点：快炸了）
		float inner = 1.0 - smoothstep(r0 - 0.03, r0, r);
		col = mix(col, col_body.rgb, inner * (1.0 - band));
		a = max(a, inner * fill * (0.7 + 0.6 * progress + 0.4 * blink));
	}
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
