shader_type spatial;
// 2026-11-30 怪死了以后尸身的叠加层（material_overlay，乘法）：整身压暗、偏一点冷灰，边缘再暗一圈，
// 一眼看得出「已经死了」（以前尸身和活着一模一样地把死亡动画放两秒多，用户说「让人以为还没死」）。
// dead 0 → 1 由 raid_mob._leave_corpse 推。乘法只会变暗，不碰原贴图。
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, cull_back;

uniform float dead = 0.0;

void fragment() {
	float nv = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 ink = vec3(0.34, 0.33, 0.37) * (1.0 - 0.45 * pow(nv, 2.0));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// 兼容渲染器：ALBEDO 被当 sRGB 转成线性，而乘法是乘在 sRGB 的画面上 —— 桌面是线性乘 ink（≈ 画面亮度 × ink^(1/2.2)），
	// 这里要乘出同样的 ink^(1/2.2)，所以写 ink^(1/4.84)（实测 1/2.2 时尸身近乎纯黑）
	ink = pow(ink, vec3(1.0 / 4.84));
#endif
	ALBEDO = mix(vec3(1.0), ink, dead);
}
