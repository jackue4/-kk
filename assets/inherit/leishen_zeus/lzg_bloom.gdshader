// 羽状雷爆（lz_grand.bloom）：一圈由细丝聚成的光羽从一个点绽开（丝的画法同 shaders/nova_fx/nv_plume.gdshader，那张是一蓬，这张是一整圈）。
// 负责人 2026-12-15：「三角形像刺一样的爆炸太丑，周围爆开的特效要细腻」—— 所以没有一条直边、没有一个实心尖角。
// bill 1 = 朝镜头；0 = 平铺（贴地的震波）。rise 0 → 1 冲出去；fade 0 → 1 从芯往外散。fan = 往世界哪个方向偏（长度 0~1）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float bill = 1.0;
uniform float t = 0.0;
uniform float rise = 1.0;
uniform float fade = 0.0;
uniform float lobes = 9.0;
uniform float seed = 0.0;
uniform float hole = 0.0;        // 中间空多大（贴地的圈用）
uniform float core = 1.0;        // 中间那颗白芯多大
uniform float curl = 0.35;
uniform vec3 fan = vec3(0.0);
varying vec2 fv;

void vertex() {
	if (bill > 0.5) {
		float s = length(MODEL_MATRIX[0].xyz);
		vec3 c = MODEL_MATRIX[3].xyz;
		vec3 rx = INV_VIEW_MATRIX[0].xyz;
		vec3 uy = INV_VIEW_MATRIX[1].xyz;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(rx * s, 0.0), vec4(uy * s, 0.0), vec4(INV_VIEW_MATRIX[2].xyz * s, 0.0), vec4(c, 1.0));
		fv = vec2(dot(fan, rx), dot(fan, uy));
	} else {
		fv = vec2(fan.x, -fan.z);
	}
}

// 角向首尾相接的值噪声
float pn(float a, float n, float v, float sd) {
	float x = a * n;
	float i = floor(x);
	float f = fract(x);
	float j = floor(v);
	float g = fract(v);
	f = f * f * (3.0 - 2.0 * f);
	g = g * g * (3.0 - 2.0 * g);
	float i1 = mod(i + 1.0, n);
	float a0 = nc_hash2(vec2(i + sd, j));
	float a1 = nc_hash2(vec2(i1 + sd, j));
	float b0 = nc_hash2(vec2(i + sd, j + 1.0));
	float b1 = nc_hash2(vec2(i1 + sd, j + 1.0));
	return mix(mix(a0, a1, f), mix(b0, b1, f), g);
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float sd = floor(seed * 37.0);
	float a = fract(atan(p.y, p.x) / TAU + 1.0 + r * r * curl * 0.12);
	vec2 dir2 = p / max(r, 0.0001);
	float bias = 1.0 + dot(dir2, fv) * 0.95 - length(fv) * 0.25;
	float lobe = pn(a, lobes, 0.5, sd);
	float hair = pn(a, 56.0, 0.5, sd + 11.0);
	float lnn = (0.36 + 0.64 * (lobe * 0.66 + hair * 0.34)) * clamp(bias, 0.18, 1.5);
	lnn = min(lnn, 0.97);
	float q = r / lnn;
	float f1 = pn(a, 60.0, r * 2.6 - t * 1.6, sd + 23.0);
	float f2 = pn(a, 150.0, r * 4.0 - t * 2.6, sd + 41.0);
	float fil = f1 * 0.56 + f2 * 0.44;
	float thr = mix(-0.2, 0.56, smoothstep(0.1, 0.95, q)) + fade * 0.34;
	float al = smoothstep(thr, thr + 0.16, fil);
	al *= 1.0 - smoothstep(0.6, 1.0, q);
	al *= 0.95;
	// 极细的白线，冲得比身子远
	float hl = smoothstep(0.82, 0.92, pn(a, 190.0, r * 1.6 - t * 2.0, sd + 5.0));
	hl *= (1.0 - smoothstep(0.75, 1.3, q)) * (1.0 - fade);
	float heat = pow(1.0 - clamp(q, 0.0, 1.0), 1.5) * (0.65 + 0.7 * fil) * (1.0 - fade * 0.6);
	vec3 col = mix(c_deep.rgb, c_body.rgb, smoothstep(0.03, 0.16, heat));
	float rim = smoothstep(0.62, 0.8, pn(a, 17.0, r * 1.7 - t * 0.4, sd + 71.0));
	col = mix(col, c_acc.rgb, rim * 0.85 * (1.0 - smoothstep(0.25, 0.5, heat)));
	col = mix(col, c_light.rgb, smoothstep(0.26, 0.5, heat));
	col = mix(col, c_white.rgb, smoothstep(0.62, 0.85, heat));
	col = mix(col, c_white.rgb, hl * 0.85);
	al = max(al, hl * 0.85);
	// 梢外面顺着丝飞出去的短划
	float bn = floor(a * 46.0);
	float hh = nc_hash(bn + sd * 3.0);
	float py = rise * (0.55 + 0.45 * hh);
	float dash = (1.0 - smoothstep(0.02, 0.05, abs(r - py))) * (1.0 - smoothstep(0.06, 0.2, abs(fract(a * 46.0) - 0.5))) * step(0.5, hh) * (1.0 - smoothstep(0.5, 1.0, fade));
	col = mix(col, c_white.rgb, dash);
	al = max(al, dash);
	// 冲出去：没到的地方没有，头上那一截亮
	float hd = r - rise * 1.15 + (hair - 0.5) * 0.22;
	al *= 1.0 - smoothstep(-0.06, 0.0, hd);
	col = mix(col, c_white.rgb, (1.0 - smoothstep(0.0, 0.12, -hd)) * (1.0 - smoothstep(0.8, 1.0, rise)) * 0.6);
	// 散：从芯往外空
	float lo = max(fade * 0.95 - 0.12, hole);
	al *= smoothstep(lo, lo + 0.16, r + (fil - 0.5) * 0.12 + (hole < 0.001 ? 0.16 * (1.0 - step(0.001, fade)) : 0.0));
	al *= 1.0 - smoothstep(0.6, 1.0, fade);
	// 光：芯上一小颗白 + 很淡的一团本色
	float gl = exp(-r * 3.4) * (1.0 - smoothstep(0.1, 0.8, fade)) * 0.55 * step(hole, 0.001) * smoothstep(0.0, 0.3, rise);
	float ct = core * 0.11 * (1.0 - smoothstep(0.0, 0.45, fade));
	float cw = 1.0 - smoothstep(ct * 0.6, ct + 0.02, r);
	cw *= step(0.005, ct);
	vec3 outc = col * al;
	outc = mix(outc, c_white.rgb, cw);
	al = max(al, cw);
	outc += c_body.rgb * gl * (1.0 - al);
	ALBEDO = outc;
	ALPHA = clamp(al, 0.0, 1.0);
}
