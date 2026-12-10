// boss_kit（原涩谷 Boss）「晶脉裂地」的地缝（Relink 视频里地面裂开、缝里透出霓虹光）：一条贴地的长条，UV.x 沿裂缝 0~1、UV.y 横跨 0~1。
// 宽度沿着走向按值噪声锯齿变化，中间白芯、两边品红、最外一道墨线（全硬边）；heat 0~1 = 裂开的程度（宽度 + 白芯一起长）；reach 0~1 = 从起点裂到哪儿了。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.99, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.2, 0.7, 1.0);
uniform vec4 ink : source_color = vec4(0.12, 0.03, 0.18, 1.0);
uniform float heat = 0.0;
uniform float reach = 1.0;
uniform float t = 0.0;
uniform float len = 60.0;        // 实际长度（米）：锯齿的密度按米算

float h1(float x) {
	return fract(sin(x * 91.7) * 43758.5453);
}

float vnoise(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(h1(i), h1(i + 1.0), f);         // 线性插值 = 折线，裂缝要的就是折角
}

void fragment() {
	if (UV.x > reach) {
		discard;
	}
	float m = UV.x * len;
	float w = (0.35 + 0.65 * vnoise(m * 0.45)) * heat;
	w *= smoothstep(0.0, 0.04, UV.x) * (1.0 - smoothstep(reach - 0.05, reach, UV.x) * 0.7);
	float y = abs(UV.y - 0.5) * 2.0 + (vnoise(m * 1.7 + 13.0) - 0.5) * 0.25;
	if (y > w) {
		discard;
	}
	float flick = 0.85 + 0.15 * sin(t * 30.0 + m);
	vec3 c;
	if (y > w - 0.12) {
		c = ink.rgb;
	} else if (y < w * 0.35 * flick) {
		c = core.rgb;
	} else {
		c = body.rgb;
	}
	ALBEDO = c;
}
