shader_type spatial;
// 生物模型的叠加层（material_overlay）：受击闪光 + 精英 / Boss / 高品阶掉落的轮廓泛光 + 暗的区域里所有怪都有的一圈轮廓光。
// 只加亮、不改原贴图；不用的时候脚本会把叠加层摘掉，不多一遍绘制。
// 2026-11-30 受击闪光改成「先白后红」：flash 从 1 往 0 掉，前一小段是整身白闪，之后褪成 hit_col（朱红）的一层底 + 边缘一圈红光，
// 一下一下打上去看得出「挨打变色」（以前 0.14 秒的纯白一闪，连段里几乎看不见）。
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.2);
uniform float rim = 0.0;      // 轮廓泛光强度（精英 / Boss，会呼吸）
uniform float flash = 0.0;    // 受击闪光（1 → 0）
uniform vec3 hit_col : source_color = vec3(1.0, 0.22, 0.10);
uniform vec3 edge_col : source_color = vec3(1.0, 1.0, 1.0);
uniform float edge = 0.0;     // 区域给的轮廓光（血色禁地 / 坠魔谷）：边上一圈亮、全身再垫一点底，深色的怪不会融进深色的地

void fragment() {
	float nv = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float f = pow(nv, 3.2);
	float pulse = 0.8 + 0.2 * sin(TIME * 3.0);
	float w = smoothstep(0.62, 1.0, flash);                 // 白闪那一段
	vec3 hc = mix(hit_col * 0.55, vec3(0.95), w) * flash   // 全身：白 → 一层红底
		+ hit_col * pow(nv, 1.8) * flash * 1.3;            // 边缘：一圈红光
	ALBEDO = tint * (f * rim * pulse + rim * 0.04) + edge_col * edge * (pow(nv, 2.6) * 1.1 + 0.035) + hc;
}
