shader_type spatial;
// Boss 身上的叠加层（material_overlay；bk_boss.gd、raid_mob.gd 的首领用）：常驻的轮廓泛光 + 区域轮廓光 + 受击（bk_hit.gdshaderinc）。
// 小怪 / 精英照旧用 creature_overlay.gdshader（先白后红）；Boss 个头大，整身闪白会糊掉半个屏幕，2026-12-16 起不用那套。
// 预乘混合：rgb 往上加，a 往下压（裂纹的深色勾边靠它，亮色的身子上才看得清）。
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled;

#include "res://shaders/boss_kit/bk_hit.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.2);
uniform float rim = 0.0;
uniform float flash = 0.0;         // 挨着打：只亮轮廓边，脚本平滑过
uniform vec3 edge_col : source_color = vec3(1.0, 1.0, 1.0);
uniform float edge = 0.0;

void fragment() {
	float nv = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float pulse = 0.8 + 0.2 * sin(TIME * 3.0);
	vec3 c = tint * (pow(nv, 3.2) * rim * pulse + rim * 0.04) + edge_col * edge * (pow(nv, 2.6) * 1.1 + 0.035)
			+ bh_col * pow(nv, 3.0) * flash * 0.45;
	float a = 0.0;
	if (bh_n > 0) {
		vec4 h = bk_hit((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz));
		c = c * (1.0 - h.a) + h.rgb;
		a = h.a;
	}
	ALBEDO = c;
	ALPHA = a;
}
