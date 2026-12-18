// NovaFx 闪光（一张永远正对镜头的面片，半宽 1）：白芯 + 两层光晕 + 一圈细碎的放射光丝 + 长短不一的星芒 + 横向拉丝 + 一道往外跑的细环。
// 爆点 / 炮口 / 蓄力的光 / 命中都用它，各层的分量由参数配。k：0 刚亮 → 1 灭。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float k = 0.0;
uniform float t = 0.0;
uniform float power = 1.0;
uniform float seed = 0.0;
uniform float core_r = 0.16;     // 白芯半径
uniform float rays = 1.0;        // 放射光丝
uniform float spikes = 1.0;      // 星芒（几根长的）
uniform float spike_n = 6.0;
uniform float streak = 0.6;      // 横向拉丝（镜头眩光那一道）
uniform float ring = 1.0;        // 往外跑的细环
uniform float hold = 0.0;        // 1 = 常亮（蓄力光）：不按 k 衰减，只呼吸

void vertex() {
	mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mv = mv * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = mv;
	MODELVIEW_NORMAL_MATRIX = mat3(mv);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float a01 = ang / 6.2831853 + 0.5;
	float edge = 1.0 - smoothstep(0.72, 1.0, r);
	// 亮度曲线：一下子亮起来，再慢慢收
	float life = mix((1.0 - k) * (1.0 - k), 0.85 + 0.15 * sin(t * 7.0 + seed * 9.0), hold);
	float grow = mix(0.55 + 0.45 * (1.0 - nv_sq(1.0 - k)), 1.0, hold);
	float rr = r / max(grow, 0.01);
	// 白芯：实心小圆，边上一圈亮色
	float cr = core_r * mix(1.0 - k * 0.7, 1.0, hold);
	float core = 1.0 - smoothstep(cr * 0.55, cr, rr);
	float core_rim = (1.0 - smoothstep(cr, cr * 1.9, rr)) * (1.0 - core);
	// 光晕两层
	float g1 = max(exp(-rr * rr * 9.0) - 0.0001, 0.0);
	float g2 = max(exp(-rr * rr * 2.2) - 0.11, 0.0);
	// 放射光丝：极坐标查长条纹，角向密、径向拉长；里面亮外面淡，慢慢转
	float n1 = texture(nz_b, vec2(rr * 0.22 - t * 0.25 + seed, a01 * 3.0 + seed * 1.7)).r;
	float n2 = texture(nz_b, vec2(rr * 0.13 + t * 0.12 + seed * 2.3, a01 * 5.0 - t * 0.02)).r;
	float fil = pow(clamp(n1 * 0.7 + n2 * 0.6, 0.0, 1.0), 2.4);
	float ray = fil * exp(-rr * 3.0) * smoothstep(cr * 0.6, cr * 2.2, rr) * 2.2;
	// 星芒：spike_n 根，长短粗细各不相同
	float sa = a01 * spike_n + seed;
	float si = floor(sa);
	float sf = abs(fract(sa) - 0.5) * 2.0;                    // 0 = 芒的正中
	float len = 0.45 + 0.55 * nv_hash(si + seed * 13.0);
	float wdt = 0.05 + 0.05 * nv_hash(si * 3.1 + 1.7);
	float sp = (1.0 - smoothstep(0.0, wdt / max(rr * 2.5, 0.25), sf)) * (1.0 - smoothstep(0.0, len, rr)) * smoothstep(0.0, cr, rr + 0.02);
	sp *= sp;
	// 横向拉丝
	float st = exp(-abs(p.y) * 34.0 / max(life, 0.2)) * exp(-abs(p.x) * 2.4) + exp(-abs(p.y) * 9.0) * exp(-abs(p.x) * 5.0) * 0.25;
	// 往外跑的细环
	float rg_r = mix(0.12, 0.86, 1.0 - nv_sq(1.0 - k));
	float rg = exp(-nv_sq((r - rg_r) / 0.018)) * (1.0 - k) * (0.6 + 0.6 * fil);
	rg += exp(-nv_sq((r - rg_r * 0.82) / 0.008)) * (1.0 - k) * 0.5;

	vec3 col = c_core.rgb * (core * 1.25 + g1 * 0.9);
	col += c_hot.rgb * (core_rim * 0.9 + g1 * 0.5 + ray * rays * 0.8 + sp * spikes * 1.1 + st * streak * 0.9 + rg * ring * mix(1.0, 0.0, hold));
	col += c_body.rgb * (g2 * 0.75 + ray * rays * 0.5 + sp * spikes * 0.35);
	col += c_deep.rgb * g2 * 0.35;
	col *= edge * life * power * gain;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(core * 0.9 * life * edge, 0.0, 1.0);
}
