// NovaFx 爆炸火球壳（球网格，半径 1）：爆炸的「大形」—— 一颗迅速胀开的火球，表面是往上翻的火舌纹，
// 正对镜头的一面白热、轮廓一圈是本色 → 深红，然后从噪声暗处烧穿成一个个洞、只剩几缕挂着的火。k：0 刚炸 → 1 烧没。
// 轮廓不是光滑的球：顶点按噪声鼓出去一点，边缘再按噪声镂空。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float k = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float heat = 1.0;
uniform float dome = 0.0;      // 1 = 贴地的半球（下半截不画）

varying float v_n;
varying float v_y;

void vertex() {
	float n = textureLod(nz_a, UV * vec2(2.0, 1.0) + vec2(seed, seed * 0.7 - t * 0.2), 0.0).g;
	v_n = n;
	v_y = VERTEX.y;
	VERTEX *= 1.0 + (n - 0.5) * 0.34 * (0.4 + k);
}

void fragment() {
	if (dome > 0.5 && v_y < -0.02) {
		discard;
	}
	float f = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec2 uv = UV * vec2(3.0, 1.5) + vec2(seed, seed * 1.3);
	float n1 = texture(nz_b, uv + vec2(0.0, t * 0.55)).g;
	float n2 = texture(nz_a, uv * 1.6 + vec2(t * 0.07, t * 0.38)).g;
	float n3 = texture(nz_a, uv * 3.5 + vec2(0.0, t * 0.2)).a;
	float n = n1 * 0.5 + n2 * 0.36 + n3 * 0.14;
	// 轮廓镂空 + 整体烧穿
	float shape = f * 0.75 + n * 0.75;
	float th = mix(0.16, 1.3, pow(k, 1.15));
	float body = smoothstep(th, th + 0.045, shape);
	float x = (shape - th) * 1.15 + (heat - 0.64) * (1.0 - k * 0.9) + f * 0.16 * (1.0 - k);
	vec3 col = nv_ramp(x);
	col = mix(col, mix(c_deep.rgb, c_dark.rgb, 0.5), smoothstep(0.5, 1.0, k) * (1.0 - clamp(x, 0.0, 1.0)) * 0.85);
	float rim = smoothstep(th, th + 0.03, shape) * (1.0 - smoothstep(th + 0.03, th + 0.12, shape));
	col += c_hot.rgb * rim * 0.6 * (1.0 - k * 0.6);
	col *= gain;
	float near = smoothstep(3.0, 16.0, -VERTEX.z);
	ALBEDO = nv_tone(col) * body * near;
	ALPHA = body * mix(0.97, 0.8, k) * near;
}
