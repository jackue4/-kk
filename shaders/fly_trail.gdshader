shader_type spatial;
// 2026-12-07 空战飞扑拖尾（scripts/fly_trail.gd）：动漫风硬边光带 —— 白芯 / 色边 / 一道细墨线，不半透明；
// UV.x = 这一点的年龄（0 头 → 1 尾，到 1 就剥光），UV.y = 横向 0~1。越老越窄，边缘按年龄起伏剥落成锯齿。
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec4 core_col : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 edge_col : source_color = vec4(0.45, 0.75, 1.0, 1.0);
uniform vec4 ink_col : source_color = vec4(0.06, 0.1, 0.22, 1.0);
uniform float head_round = 0.05;

void fragment() {
	float life = clamp(UV.x, 0.0, 1.0);
	float y = abs(UV.y * 2.0 - 1.0);
	float w = pow(1.0 - life, 0.8);
	w *= 0.86 + 0.14 * sin(life * 41.0 - TIME * 29.0);
	w *= smoothstep(0.0, head_round, life + 0.012);      // 头上收圆一点，不是平切
	if (y > w) {
		discard;
	}
	vec3 c = y < w * 0.42 ? core_col.rgb : (y < w * 0.84 ? edge_col.rgb : ink_col.rgb);
	ALBEDO = c;
}
