// 落英回风（2026-12-02）：花瓣（本文件夹唯一新着色器；kit.warm_nodes 预热 MultiMesh 版 + 普通版）。不读屏幕、不采噪声。
// 动漫渲染风（inherit-forge「特效统一风格」）：三个硬边色阶 —— 深玫红芯（瓣根）/ 粉瓣 / 瓣尖亮，外圈一道墨边，中线一道硬的暗瓣脉；没有柔和渐变 / 光晕。
// 为什么新写：现成的着色器里没有「一片带缺口的花瓣」这种形（dragon_half 是方块件、vfx_sprite 是线和针），落英的花瓣刃 / 轨迹 / 风墙全靠它。
// 一片花瓣画在一张方片上：UV.y 0 = 瓣根 → 1 = 瓣尖（尖上一个 V 口）。
// use_inst：MultiMesh 的实例色只用 alpha（出生那一下），RGB 不用（兼容渲染器把实例色当 sRGB，颜色一律走 source_color 的 uniform）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 col_core : source_color = vec3(0.35, 0.08, 0.18);
uniform vec3 col_body : source_color = vec3(1.0, 0.62, 0.78);
uniform vec3 col_hi : source_color = vec3(1.0, 0.94, 0.96);
uniform vec3 col_ink : source_color = vec3(0.1, 0.02, 0.05);
uniform float alpha = 1.0;
uniform float glow = 1.0;
uniform float ink_w = 0.14;
uniform bool use_inst = false;

varying float v_a;

void vertex() {
	v_a = use_inst ? COLOR.a : 1.0;
}

// 硬边：v < e 为 1（只留 1 像素抗锯齿）
float hard(float v, float e) {
	float aa = max(fwidth(v), 1e-4);
	return 1.0 - smoothstep(e - aa, e + aa, v);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	// 瓣形：根窄、中间最宽、尖上收（一滴倒过来的水 + 尖上一个 V 口）
	float w = sin(clamp(p.y, 0.0, 1.0) * 3.14159 * 0.94) * (0.42 + 0.58 * p.y) * 0.98;
	float notch = max(0.0, 0.16 - abs(p.x) * 0.9) * smoothstep(0.78, 1.0, p.y) * 1.6;
	float d = abs(p.x) - w;
	float top = p.y - (1.0 - notch);
	float sd = max(d, max(top, -p.y));
	float inside = hard(sd, 0.0);
	float body = hard(sd, -ink_w);
	// 三阶：瓣根深芯（y < 0.3）/ 粉瓣 / 瓣尖亮（y > 0.72，只在瓣的中间那条）
	vec3 c = mix(col_core, col_body, 1.0 - hard(p.y, 0.3));
	c = mix(c, col_hi, (1.0 - hard(p.y, 0.72)) * hard(abs(p.x), w * 0.55) * 0.85);
	// 觉醒 / 星火：瓣根那块再亮一档（硬边）
	c = mix(c, col_body * 1.25, hard(p.y, 0.14) * clamp(glow - 1.0, 0.0, 1.0));
	// 瓣脉：中线一道硬的暗线（中段）
	c = mix(c, col_core, hard(abs(p.x), 0.04) * (1.0 - hard(p.y, 0.14)) * hard(p.y, 0.8) * 0.6);
	c = mix(col_ink, c, body);
	ALBEDO = c;
	ALPHA = inside * alpha * v_a;
}
