// boss_kit（原涩谷 Boss） 爆点的「花瓣火团」（Relink 视频里光柱砸地后炸开的那种卷边火瓣）：一张竖着的卡片，UV 0~1，形状是一片根细梢宽的火瓣。
// 三档平涂：根部白芯、中段品红、梢部紫，外沿墨线；burn 0~1 从梢往根一截截硬切掉（收尾不淡出）。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec4 core : source_color = vec4(1.0, 0.95, 0.99, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.22, 0.72, 1.0);
uniform vec4 tip : source_color = vec4(0.58, 0.28, 1.0, 1.0);
uniform vec4 ink : source_color = vec4(0.16, 0.04, 0.22, 1.0);
uniform float burn = 0.0;
uniform float seed = 0.0;

void fragment() {
	float y = 1.0 - UV.y;                       // 0 根 → 1 梢
	float x = UV.x * 2.0 - 1.0;
	float wid = sin(clamp(y, 0.0, 1.0) * 3.14159) * (0.55 + 0.45 * y);
	wid *= 0.9 + 0.1 * sin(y * 17.0 + seed * 6.0);
	float curl = sin(y * 3.0 + seed * 4.0) * 0.25 * y;
	float d = abs(x - curl) - wid;
	if (d > 0.0 || y > 1.0 - burn) {
		discard;
	}
	vec3 c;
	if (d > -0.1) {
		c = ink.rgb;
	} else if (y < 0.3) {
		c = core.rgb;
	} else if (y < 0.72) {
		c = body.rgb;
	} else {
		c = tip.rgb;
	}
	ALBEDO = c;
}
