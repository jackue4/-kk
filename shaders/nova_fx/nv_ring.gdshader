// NovaFx 地面冲击环（贴地方片，半宽 1 = 最大半径）：一道往外推的冲击前沿。
// 前沿是一条被细碎放射纹咬断的白热细线，后面拖一截往外甩的速度纹（越往里越淡、越碎），再往里是一摊很淡的余热；
// 前沿外侧一圈软光晕。r = 前沿现在的半径（0~1），w = 拖尾有多宽（0~1），k = 0 刚出 → 1 散掉（从拖尾开始烧没，前沿最后断成点）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float r = 0.5;
uniform float w = 0.25;
uniform float k = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float turns = 6.0;     // 放射纹一圈重复几次（按周长配，整数）
uniform float heat = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float a01 = atan(p.y, p.x) / 6.2831853 + 0.5;
	float edge = 1.0 - smoothstep(0.94, 1.0, d);
	// 放射纹：角向 = V（密），径向 = U（长条纹的长轴）
	float s1 = texture(nz_b, vec2(d * 0.9 / max(w * 2.4, 0.05) - t * 0.9 + seed, a01 * turns)).r;
	float s2 = texture(nz_b, vec2(d * 0.5 / max(w * 2.4, 0.05) - t * 0.5 + seed * 3.0, a01 * turns * 2.0 + 0.37)).r;
	float cl = texture(nz_a, vec2(a01 * turns * 0.5 + seed, d * 1.5 - t * 0.2)).r;
	float streak = clamp(s1 * 0.75 + s2 * 0.5, 0.0, 1.0);
	// 前沿：位置被噪声推得不那么圆整
	float rf = r * (1.0 + (cl - 0.5) * 0.05);
	float x = (d - rf) / max(w, 0.001);           // 0 = 前沿，负 = 里面（拖尾），正 = 外面
	float front = exp(-nv_sq((d - rf) / max(0.012 + 0.01 * w, 0.004)));
	float trail = smoothstep(-1.0, -0.02, x) * (1.0 - step(0.0, x));
	trail *= trail * trail;
	float pool = (1.0 - smoothstep(0.0, rf, d)) * 0.0 + smoothstep(-2.2, -0.6, x) * (1.0 - step(0.0, x)) * 0.18;
	float glow_out = exp(-max(x, 0.0) * 9.0) * step(0.0, x) * 0.55 + exp(-nv_sq(x * 2.6)) * 0.3;
	// 溶解：拖尾按条纹烧
	float th = mix(0.22, 1.05, k);
	float body = smoothstep(th, th + 0.12, trail * (0.15 + streak * 1.15) + front * (0.6 + streak * 0.5) * (1.0 - k * k));
	float temp = trail * (0.3 + streak * 0.55) + front * (0.38 + streak * 0.6) + (heat - 0.5) * 0.4 - k * 0.35;
	float a = body * (0.4 + 0.5 * front) * (1.0 - k * 0.5);
	vec3 col = nv_ramp(temp) * a;
	// 加色的部分：前沿白线、外侧光晕、里面的余热
	float fl = (1.0 - k) * (1.0 - k);
	col += c_core.rgb * front * (0.12 + 0.95 * streak * streak) * fl;
	col += c_body.rgb * glow_out * fl * 0.8;
	col += c_deep.rgb * pool * fl * (0.5 + cl) * 0.35;
	col *= edge * gain;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a * edge, 0.0, 1.0);
}
