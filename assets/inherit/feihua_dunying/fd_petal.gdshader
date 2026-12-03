// 飞花遁影（2026-12-02）的花瓣：一张面片上画出来的形状（不是实体模型）。第二版按「统一动漫渲染风」：全是硬边色阶 + 墨边，不要柔和渐变。
// mode 0 一片瓣（水滴形，UV.y 1 = 瓣根）：墨根 / 胭脂芯 / 梨白瓣身 / 白芯一道 / 墨边，五块硬边色。
// mode 1 一朵五瓣梨花（头上那枝 / 腰间一圈 / 预警圈 / 花冢）：梨白瓣 / 白芯 / 胭脂花心 / 墨边。
// 透明度：实例色的 alpha（MultiMesh 一批画几十片，各自淡出）× alpha；贴着镜头的淡掉。颜色全走 source_color uniform（网页兼容渲染器一样）。
// 硬边用 fwidth 做一个像素宽的抗锯齿（还是硬边，只是不起锯齿）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 col_ink : source_color = vec3(0.06, 0.05, 0.08);
uniform vec3 col_body : source_color = vec3(0.95, 0.93, 0.9);
uniform vec3 col_hi : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 col_acc : source_color = vec3(0.95, 0.35, 0.5);
uniform int mode = 0;
uniform float alpha = 1.0;

varying float inst_a;

void vertex() {
	inst_a = COLOR.a;
}

float hard(float e, float x) {
	float w = max(fwidth(x), 1e-4);
	return smoothstep(e - w, e + w, x);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d;
	float core;
	float root = 0.0;
	float shine;
	if (mode == 1) {
		float r = length(p);
		float a = atan(p.y, p.x);
		float petal = 0.62 + 0.3 * cos(a * 5.0);
		d = r / petal;
		core = 1.0 - hard(0.24, r);
		shine = (1.0 - hard(0.55, d)) * hard(0.3, d);
	} else {
		float t = clamp((1.0 - p.y) * 0.5, 0.0, 1.0);      // 0 = 瓣根，1 = 瓣尖
		float w = 1.6 * pow(t, 0.55) * sqrt(1.0 - t) + 0.001;
		d = abs(p.x) / w;
		core = (1.0 - hard(0.3, t)) * (1.0 - hard(0.55, d));
		root = 1.0 - hard(0.09, t);
		shine = (1.0 - hard(0.22, abs(p.x) / w)) * hard(0.35, t) * (1.0 - hard(0.85, t));
	}
	if (d > 1.0) {
		discard;
	}
	vec3 c = col_body;
	c = mix(c, col_hi, shine);
	c = mix(c, col_acc, core);
	c = mix(c, col_ink, root);
	c = mix(c, col_ink, hard(0.8, d));
	ALBEDO = c;
	ALPHA = alpha * inst_a * smoothstep(1.2, 3.0, length(VERTEX));      // 贴着镜头的花瓣淡掉（手册第七条）
}
