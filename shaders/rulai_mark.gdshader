shader_type spatial;
// 如来神掌的地面掌影 / 预警圈（scripts/inherit/fozhang/rulai_palm.gd）：贴着地形铺的一张网格，遮罩图 R = 掌形、G = 9 米圈、B = 圈的暗晕。
// 掌影是一块压下来的暗影（深赤褐），边上一圈细金线；越接近落掌越浓、金线越亮（读得出「还剩多久」）。
// 不测深度会盖住人，所以照常测深度、网格抬离地面一点；不写深度（不挡别的透明特效）。
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec4 shade : source_color = vec4(0.16, 0.04, 0.02, 1.0);
uniform vec4 edge_col : source_color = vec4(1.0, 0.78, 0.35, 1.0);
uniform float k = 0.0;          // 0 … 1：预警进度（掌影浓度）
uniform float ring_k = 0.0;     // 预警圈的亮度
uniform float fade = 1.0;       // 整体淡出

void fragment() {
	vec3 m = texture(mask, UV).rgb;
	float palm = m.r;
	float edge = clamp(palm * (1.0 - palm) * 4.0, 0.0, 1.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 18.0);
	vec3 col = mix(shade.rgb, edge_col.rgb, edge * (0.5 + 0.5 * k));
	float a = palm * (0.4 + 0.45 * k) + edge * 0.6 * k * pulse;
	float halo = m.b * (1.0 - m.g);
	col = mix(col, shade.rgb, halo);
	a = max(a, halo * 0.5 * ring_k);
	col = mix(col, edge_col.rgb, m.g);
	a = max(a, m.g * ring_k * pulse);
	ALBEDO = col;
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
