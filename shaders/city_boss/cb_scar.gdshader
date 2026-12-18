// 涩谷 Boss 砸过 / 打过的地面（贴地方片，半宽 1）：从落点往外裂开的一片星形裂纹，缝里烧着热光，慢慢凉成靛紫再合上；中间一块烧黑的不规则印子。
// k = 0 → 1 走完一生（脚本按寿命给）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/city_boss/cb_inc.gdshaderinc"

uniform float k = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float an = atan(p.y, p.x) / 6.2831853 + 0.5;
	// 焦印：外沿咬毛，凉得比裂缝晚
	float n1 = texture(nz_a, p * 0.55 + seed).r;
	float n2 = textureLod(nz_b, vec2(r * 0.5 + seed, an * 3.0), 1.0).r;
	float spread = min(k / 0.06, 1.0);
	float m = 0.60 * (0.4 + 0.6 * spread) - r + (n1 - 0.5) * 0.35 + (n2 - 0.42) * 0.28;
	float gone = smoothstep(0.55, 1.0, k);
	float burn = cb_st(0.0, m - gone * 0.75);
	float a = burn * 0.62;
	vec3 col = p_ind * 0.14 * a;
	// 焦印的边：头半程一圈烫的
	float hot = 1.0 - smoothstep(0.05, 0.55, k);
	float rim = burn * (1.0 - cb_st(0.045, m - gone * 0.75));
	col = mix(col, cb_hot(0.2 + 0.75 * hot) * mix(0.5, 1.15, hot), rim * 0.95);
	a = max(a, rim * 0.95);
	// 星形裂纹：角向 × 对数半径去查，越往外越细越断
	vec2 pol = vec2(an * 2.0, log(r + 0.05) * 0.20 - 0.1);
	float c1 = textureLod(nz_b, pol + seed, 0.5).b;
	float c2 = textureLod(nz_b, pol * vec2(2.0, 2.0) + seed * 1.7, 0.5).b;
	float front = 0.30 + 0.70 * spread;
	float ck = max(cb_st(mix(0.40, 0.86, r), c1), cb_st(mix(0.58, 1.02, r), c2)) * smoothstep(front, front - 0.12, r + (n1 - 0.5) * 0.25);
	ck *= 1.0 - smoothstep(0.75, 1.0, k + r * 0.25);
	float h = clamp(1.05 * hot + 0.16 - r * 0.45 + (n2 - 0.42) * 0.5, 0.0, 1.0);
	vec3 cc = mix(cb_hot(h) * mix(0.9, 1.25, hot), p_vio * 0.8, smoothstep(0.45, 0.9, k));
	col = mix(col, cc, ck);
	a = max(a, ck);
	// 地面被映亮一摊
	float g = exp(-r * r * 4.0) * smoothstep(1.0, 0.8, r) * hot * hot;
	col += mix(p_cor, p_mag, 0.4) * g * 0.45;
	ALBEDO = cb_tone(col);
	ALPHA = clamp(a, 0.0, 1.0);
}
