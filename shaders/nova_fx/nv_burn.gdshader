// NovaFx 地上烧着的一块（贴地方片）：圆（shape 0）或长条（shape 1，aspect = 长 ÷ 宽，长轴沿 UV.x）。
// 焦黑的底（边缘是烧出来的不规则形，不是一个正圆）+ 底里透出来的熔纹（裂纹噪声，一明一暗地喘）+ 滚动的余火（细胞噪声）
// + 边界上一圈跳动的火线（玩家看这圈线判断哪里不能站）。上面真正立起来的火苗由粒子出（scripts/nova_fx/nv.gd 的 burn_*）。
// size = 这块有多大（米，圆 = 半径、条 = 半宽），纹理按米铺。k：0 → 1 烧起来，再 → 0 灭。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float k = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float shape = 0.0;
uniform float aspect = 1.0;
uniform float size = 6.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 m;
	float mk;
	if (shape < 0.5) {
		m = p * size;
		mk = 1.0 - length(p);
	} else {
		m = vec2(p.x * size * aspect, p.y * size);
		mk = min(1.0 - abs(p.y), (1.0 - abs(p.x)) * aspect);
	}
	float n1 = texture(nz_a, m * 0.035 + seed).r;
	float n2 = texture(nz_a, m * 0.12 + seed * 2.0).a;
	float mm = mk + (n1 - 0.5) * 0.42 + (n2 - 0.5) * 0.12;
	float th = mix(0.75, 0.06, k);
	float body = smoothstep(th, th + 0.05, mm);
	// 边界火线：贴着边缘的一圈，沿边跳
	float fl = texture(nz_b, m * 0.06 + vec2(0.0, -t * 0.6) + seed).g;
	float edge_line = body * (1.0 - smoothstep(th + 0.03, th + 0.16 + fl * 0.14, mm));
	// 熔纹（稀、亮，一明一暗地喘）+ 一层慢慢流的余热（中间烫、边上冷）
	float vein = texture(nz_b, m * 0.05 + vec2(seed * 1.3, seed)).b;
	float breathe = 0.55 + 0.45 * sin(t * 2.3 + n1 * 9.0);
	float flow1 = texture(nz_a, m * 0.05 + vec2(t * 0.04, -t * 0.07) + seed).r;
	float flow2 = texture(nz_a, m * 0.11 + vec2(-t * 0.06, -t * 0.12)).b;
	float inner = smoothstep(th + 0.05, th + 0.6, mm);
	float heatf = smoothstep(0.42, 0.85, flow1 * 0.75 + inner * 0.35) * inner;
	vec3 col = c_dark.rgb * 0.22;
	col = mix(col, c_deep.rgb * 0.55, heatf * 0.7);
	col = mix(col, nv_ramp(0.34 + flow2 * 0.6 * heatf), smoothstep(0.35, 0.8, flow2) * heatf * 0.8);
	float vk = smoothstep(0.45, 0.85, vein);
	col = mix(col, nv_ramp(0.36 + vk * 0.42 * breathe + inner * 0.12), vk * 0.92);
	col = mix(col, nv_ramp(0.66 + fl * 0.4), edge_line * 0.95);
	float a = body * (0.74 + 0.24 * max(edge_line, vk)) * smoothstep(0.0, 0.25, k);
	col *= a;
	// 边界外一圈热光
	float halo = (1.0 - smoothstep(th - 0.22, th + 0.02, mm)) * smoothstep(th - 0.3, th - 0.05, mm);
	col += c_body.rgb * halo * 0.3 * k * (0.7 + 0.3 * fl);
	col *= gain;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a, 0.0, 1.0);
}
