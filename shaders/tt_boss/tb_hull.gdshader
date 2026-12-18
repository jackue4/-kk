// TB-01「烛阴」龙身的墨描边（tb_dragon.gdshader 的 next_pass；桌面档才套）：沿法线撑开一圈、只画背面。
// 贴图镂空 / 击败烧掉的地方跟着龙身一起没（参数名和 tb_dragon 一样，脚本一起设）。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 ink : source_color = vec3(0.12, 0.02, 0.08);
uniform float w = 1.4;              // 描边多宽（模型坐标，厘米）
uniform float burn = 0.0;
uniform float burn_z0 = 230.0;
uniform float burn_z1 = -190.0;

varying vec3 v_lp;

float ih(ivec2 p) {
	uint n = uint(p.x) * 1973u + uint(p.y) * 9277u + 26699u;
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / 2147483647.0;
}

void vertex() {
	v_lp = VERTEX;
	VERTEX += NORMAL * w;
}

void fragment() {
	if (texture(tex, UV).a < 0.5) {
		discard;
	}
	if (burn > 0.001) {
		ivec2 cell = ivec2(floor(UV * vec2(32.0, 64.0)));
		float bz = clamp((v_lp.z - burn_z1) / (burn_z0 - burn_z1), 0.0, 1.0);
		if (burn * 1.45 - (1.0 - bz) - ih(cell) * 0.22 > 0.0) {
			discard;
		}
	}
	ALBEDO = ink;
}
