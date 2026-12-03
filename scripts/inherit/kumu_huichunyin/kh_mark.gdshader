// 枯木回春印（2026-12-02）：准星圈 / 预警裂纹圈 / 准星的立着光幕（本文件夹唯一新着色器；kit.warm_nodes 预热）。不读屏幕、不采噪声。
// 动漫渲染风（inherit-forge「特效统一风格」）：硬边色阶（新绿 / 亮芯 / 枯褐 / 墨边），没有柔和光晕；边缘只留 1 像素抗锯齿。
// 为什么新写：现成的圈里没有「树根纹 + 十字准线」的准星和贴着地的立式短光幕（扎根炮台要在沙地 / 草地 / 白格子上都一眼认出瞄哪）。
// mode 0 准星圈（平躺）：墨边 + 枯褐树根纹（六道根须往里伸、慢转）+ 新绿亮环
// mode 1 预警圈（平躺）：墨边 + 本色环 + 从圆心往外涨的填充（progress 0 → 1）
// mode 2 光幕（立着的一圈短圆筒，UV.y 0 底 → 1 顶）：底下亮、往上淡（从身后的镜头看得清准星在哪）
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform vec3 col_ink : source_color = vec3(0.05, 0.03, 0.01);
uniform vec3 col_bark : source_color = vec3(0.28, 0.18, 0.1);
uniform vec3 col_glow : source_color = vec3(0.42, 0.82, 0.3);
uniform vec3 col_hot : source_color = vec3(0.85, 1.0, 0.6);
uniform float alpha = 1.0;
uniform float progress = 0.0;
uniform float spin = 0.0;
uniform float blink = 0.0;

float hard(float v, float e) {
	float aa = max(fwidth(v), 1e-4);
	return 1.0 - smoothstep(e - aa, e + aa, v);
}

void fragment() {
	float a = 0.0;
	vec3 c = col_glow;
	if (mode == 2) {
		// 光幕：底下一条亮芯、中间一段新绿、顶上一道墨边；竖着的硬刻痕一明一暗（转着走）
		float y = 1.0 - UV.y;      // 0 底 → 1 顶（CylinderMesh 的 UV.y 从顶往下）
		float ticks = step(0.0, sin(UV.x * 6.2831 * 12.0 + spin * 2.0));
		float hgt = 0.55 + 0.2 * ticks;                 // 一高一矮的齿
		float on = hard(y, hgt);
		float ink = on * (1.0 - hard(y, hgt - 0.1));    // 齿顶一道墨边
		c = mix(col_glow, col_hot, hard(y, 0.14));
		c = mix(c, col_ink, ink);
		a = on * 0.92;
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float aa = max(fwidth(r) * 1.5, 0.01);
		float ink = 1.0 - smoothstep(0.0, aa + 0.05, abs(r - 0.96));
		float band = 1.0 - smoothstep(0.0, aa + 0.06, abs(r - 0.85));
		if (mode == 0) {
			float ang = atan(p.y, p.x) + spin;
			// 六道根须：从外圈往里伸、越往里越细
			float root = abs(sin(ang * 3.0 + sin(r * 7.0) * 0.35));
			float w = 0.16 * smoothstep(0.25, 0.85, r);
			float roots = (1.0 - smoothstep(w - aa * 2.0, w, root)) * smoothstep(0.3, 0.45, r) * (1.0 - smoothstep(0.84, 0.9, r));
			float core = hard(r, 0.12);
			// 十字准线（四道短刻痕，从内圈往外）：沙地 / 草地上一眼认出「瞄的是这里」
			float cross_t = (1.0 - smoothstep(0.0, 0.05 + aa, min(abs(p.x), abs(p.y)))) * smoothstep(0.18, 0.24, r) * (1.0 - smoothstep(0.4, 0.46, r));
			c = mix(col_bark, col_glow, clamp(band + core + cross_t + blink * 0.3, 0.0, 1.0));
			c = mix(c, col_hot, max(core * 0.6, cross_t * 0.5));
			a = max(max(band, roots * 0.9), max(core, cross_t));
			c = mix(col_ink, c, clamp(band + roots * 0.8 + core + cross_t, 0.0, 1.0));
			a = max(a, ink * 0.9);
			// 圈里铺一层淡墨（亮的地上靠它压出一块，暗的地上靠亮环）
			a = max(a, 0.22 * step(r, 0.92));
		} else {
			float fill = hard(r, progress) * 0.32 * step(0.001, progress);
			float edge = hard(abs(r - progress), 0.035) * step(0.001, progress) * step(r, 0.99);
			c = mix(col_glow, col_hot, max(edge, step(0.5, blink) * band * 0.6));
			a = max(max(band, fill), edge * 0.9);
			c = mix(col_ink, c, clamp(band + fill * 3.0 + edge, 0.0, 1.0));
			a = max(a, ink * 0.9);
		}
		a *= step(r, 1.0);
	}
	ALBEDO = c;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
