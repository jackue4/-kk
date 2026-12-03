// 逐影飞星（2026-12-02）：贴地的「影位」标记 / 预警圈 / 星芒点（不读屏幕、不采噪声；本文件夹唯一新着色器，kit.warm_nodes 预热）。
// 动漫渲染风（inherit-forge「特效统一风格」）：每样东西 2~3 个硬边色阶（星银芯 / 夜靛本色 / 墨边），没有柔和光晕；边缘只留 1 像素抗锯齿。
// 为什么新写：现成的圈（Vfx sprite 的细线环、zp_ring）没有「四道刻痕的影位标记」和「带墨边的四角星芒」这两种形；三种都在这一个着色器里。
// mode 0 影位标记：墨边一圈 + 夜靛环 + 四道刻痕慢转 + 中间一块淡墨（blink 时变星银小芯）
// mode 1 预警圈：墨边 + 本色环 + 从圆心往外涨的平涂填充（progress 0 → 1），涨到的那一道是星银硬线
// mode 2 星芒点（朝镜头）：四角星（硬边）= 墨边 / 夜靛身 / 星银芯三阶
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform bool billboard = false;
uniform vec3 col_ink : source_color = vec3(0.02, 0.02, 0.06);
uniform vec3 col_body : source_color = vec3(0.25, 0.25, 0.62);
uniform vec3 col_hot : source_color = vec3(0.92, 0.95, 1.0);
uniform float alpha = 1.0;
uniform float progress = 0.0;
uniform float blink = 0.0;
uniform float spin = 0.0;

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

// 硬边：v < e 为 1（只留 1 像素抗锯齿）
float hard(float v, float e) {
	float aa = max(fwidth(v), 1e-4);
	return 1.0 - smoothstep(e - aa, e + aa, v);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec3 col = col_body;
	float a = 0.0;
	if (mode == 2) {
		// 四角星的「距离」：|x|^0.5 + |y|^0.5（凹四角星），三个硬阈值 = 墨边 / 本色 / 星银芯
		vec2 q = abs(p);
		float d = sqrt(q.x) + sqrt(q.y);
		float outer = hard(d, 1.0);
		float body = hard(d, 0.82);
		float core = hard(d, 0.5);
		col = mix(col_ink, col_body, body);
		col = mix(col, col_hot, core);
		a = outer;
	} else {
		float ink = hard(abs(r - 0.95), 0.05);
		float band = hard(abs(r - 0.84), 0.055);
		float ang = atan(p.y, p.x) + spin;
		if (mode == 0) {
			// 四道刻痕（星的四个尖）往里伸
			float t4 = abs(sin(ang * 2.0));
			float ticks = hard(t4, 0.12) * (1.0 - hard(r, 0.46)) * hard(r, 0.8);
			float inner = hard(r, 0.42);
			float hot = hard(r, 0.16) * step(0.5, blink);
			col = col_ink;
			col = mix(col, col_body, max(band, ticks));
			col = mix(col, col_hot, max(hot, ticks * 0.5));
			a = max(max(band, ticks), max(ink * 0.95, inner * 0.35));
			a = max(a, hot);
		} else {
			float fill = hard(r, progress) * step(0.001, progress) * 0.38;
			float edge = hard(abs(r - progress), 0.035) * step(0.001, progress) * hard(r, 0.97);
			col = col_ink;
			col = mix(col, col_body, max(band, step(0.001, fill)));
			col = mix(col, col_hot, max(edge, band * step(0.5, blink) * 0.6));
			a = max(max(band, fill), max(edge, ink * 0.95));
		}
		a *= hard(r, 1.0);
	}
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
