// NovaFx 预警法阵（贴地方片，半宽 1 = 判定半径）：把「这一圈要挨打、还有多久」画成一枚细线法阵，而不是一个纯色圆片。
// 层次（远看 → 近看）：
//   ① 压暗的底 + 从圆心往外涨的危险色（fill：涨满 = 打下来），涨的前沿是一道亮线 —— 远处只看得见这一层，读得出范围和时间；
//   ② 边界：双线外环 + 刻度；③ 一圈慢慢转的符文带；④ 反着转的六芒 + 六枚小环；⑤ 圆心的芯；
//   ⑥ 涨过的地方地面透出熔纹（裂纹噪声），越接近涨满越亮；涨满那一下整枚白热。
// kind：0 整枚 / 1 影子（头顶有东西砸下来：一块压暗的影 + 亮边）/ 2 只有外环和刻度（余波 / 标记）。lw = 线宽（占半径的比例，脚本按半径给）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float fill = 0.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float kind = 0.0;
uniform float lw = 0.012;
uniform float appear = 1.0;     // 0 → 1：法阵画出来（从外环往里一笔笔亮）
uniform float fade = 0.0;       // 0 → 1：收掉

float ln(float d, float w, float aa) {
	return 1.0 - smoothstep(w, w + aa, abs(d));
}

// 正 n 边形的边到点的距离（半径 rad = 外接圆）
float ngon(vec2 p, float n, float rad, float rot) {
	float an = atan(p.y, p.x) + rot;
	float seg = 6.2831853 / n;
	an = mod(an, seg) - seg * 0.5;
	float r = length(p);
	return r * cos(an) - rad * cos(seg * 0.5);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float a01 = ang / 6.2831853 + 0.5;
	float aa = max(fwidth(r), 0.0015) * 1.3;
	float w = lw;
	float inside = 1.0 - smoothstep(0.985, 1.0, r);
	float L = 0.0;        // 线
	float Lh = 0.0;       // 更亮的线（白热）
	// ② 外环双线 + 刻度
	float ap = clamp(appear * 5.0, 0.0, 1.0);
	L += ln(r - 0.972, w * 1.5, aa) * ap;
	if (kind < 1.5) {
		L += ln(r - 0.915, w * 0.6, aa) * clamp(appear * 5.0 - 0.6, 0.0, 1.0);
	}
	float tk_a = abs(fract(a01 * 72.0) - 0.5) * 2.0;
	float tick = (1.0 - smoothstep(0.10, 0.16, tk_a)) * step(0.925, r) * step(r, 0.962);
	float tk12 = abs(fract(a01 * 12.0 + 0.5) - 0.5) * 2.0;
	float tick_l = (1.0 - smoothstep(0.035, 0.05, tk12)) * step(0.86, r) * step(r, 0.962);
	L += (tick * 0.7 + tick_l) * clamp(appear * 5.0 - 1.0, 0.0, 1.0);
	if (kind < 0.5) {
		// ③ 符文带（0.76 ~ 0.86，慢转）：角向 48 格 × 径向 3 行，按哈希亮 / 灭、长短不一 —— 远看是一圈字
		float ra = a01 + t * 0.012;
		float bnd = (r - 0.765) / 0.095;
		if (bnd > 0.0 && bnd < 1.0) {
			float row = floor(bnd * 3.0);
			float cell = floor(ra * 48.0);
			float h = nv_hash2(vec2(cell, row + seed * 7.0));
			float h2 = nv_hash2(vec2(cell + 31.0, row * 3.0 + seed));
			float fa = fract(ra * 48.0);
			float fr = fract(bnd * 3.0);
			float on = step(0.38, h);
			float seg = step(0.12, fa) * step(fa, 0.12 + 0.76 * (0.4 + 0.6 * h2));
			float thick = step(0.22, fr) * step(fr, 0.22 + 0.4 + 0.2 * step(0.8, h));
			float vert = step(0.85, h) * step(0.4, fa) * step(fa, 0.56) * step(0.1, fr) * step(fr, 0.95);
			L += max(on * seg * thick, vert) * 0.85 * clamp(appear * 5.0 - 1.6, 0.0, 1.0);
		}
		L += (ln(r - 0.755, w * 0.5, aa) + ln(r - 0.87, w * 0.5, aa)) * 0.8 * clamp(appear * 5.0 - 1.4, 0.0, 1.0);
		// ④ 六芒（两枚三角，反着转）+ 内环 + 六枚小环
		float rot = -t * 0.22 + seed;
		float tri_a = ngon(p, 3.0, 0.735, rot);
		float tri_b = ngon(p, 3.0, 0.735, rot + 1.0471976);
		float star = max(ln(tri_a, w * 0.7, aa), ln(tri_b, w * 0.7, aa)) * step(r, 0.74);
		float hexa = ln(ngon(p, 6.0, 0.47, rot * -1.6), w * 0.6, aa);
		float ap3 = clamp(appear * 5.0 - 2.4, 0.0, 1.0);
		L += (star + hexa * 0.9) * ap3;
		float seg6 = 6.2831853 / 6.0;
		float an6 = mod(ang + rot * 0.6, seg6) - seg6 * 0.5;
		vec2 q6 = vec2(cos(an6), sin(an6)) * r - vec2(0.60, 0.0);
		float dq = length(q6);
		L += (ln(dq - 0.062, w * 0.6, aa) + (1.0 - smoothstep(0.016, 0.022, dq))) * ap3;
		L += ln(r - 0.335, w * 0.6, aa) * ap3;
		// ⑤ 圆心
		float ap4 = clamp(appear * 5.0 - 3.2, 0.0, 1.0);
		L += (ln(r - 0.13, w * 0.9, aa) + ln(ngon(p, 4.0, 0.2, t * 0.5), w * 0.6, aa) * step(r, 0.21)) * ap4;
		Lh += (1.0 - smoothstep(0.03, 0.045, r)) * ap4;
	}
	L = clamp(L, 0.0, 1.0);
	// ① 危险色从圆心往外涨
	float fr_ = fill * 0.972;
	float filled = (1.0 - smoothstep(fr_ - aa, fr_ + aa, r)) * step(0.001, fill);
	float front = exp(-nv_sq((r - fr_) / (w * 2.2))) * step(0.001, fill) * (1.0 - step(1.0, fill));
	float pulse = 0.5 + 0.5 * sin(t * (6.0 + 10.0 * fill));
	// ⑥ 熔纹
	float vein = texture(nz_b, p * 0.9 + vec2(seed, seed * 1.7)).b;
	float cloud = texture(nz_a, p * 0.45 + vec2(t * 0.03, -t * 0.02) + seed).r;
	float molten = filled * (smoothstep(0.25, 0.8, vein) * (0.35 + 0.65 * fill) + cloud * 0.25);
	float full = step(1.0, fill);
	float show = (1.0 - fade) * inside;
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (kind > 0.5 && kind < 1.5) {
		// 影子：压暗 + 亮边，越近越实
		float sh = (1.0 - smoothstep(0.55, 0.97, r)) * (0.35 + 0.4 * fill);
		a = sh;
		col = c_dark.rgb * 0.4 * sh;
		col += c_body.rgb * L * (0.6 + 0.4 * pulse) + c_core.rgb * front;
		col += c_deep.rgb * molten * 0.5;
	} else {
		float base = (0.26 + 0.14 * fill) * (kind < 0.5 ? 1.0 : 0.0) * clamp(appear * 3.0, 0.0, 1.0);
		a = base + filled * (0.16 + 0.2 * fill) * (kind < 0.5 ? 1.0 : 0.0);
		col = c_dark.rgb * 0.55 * a;
		// 涨过的地方：危险色的底 + 熔纹
		col += c_deep.rgb * filled * (0.22 + 0.25 * fill) * (kind < 0.5 ? 1.0 : 0.0);
		col += nv_ramp(0.42 + molten * 0.6) * molten * 0.75 * (kind < 0.5 ? 1.0 : 0.0);
		// 线：没涨到的地方是本色，涨过的地方发亮
		vec3 lc = mix(c_body.rgb, c_hot.rgb, filled * 0.85 + pulse * 0.15);
		col += lc * L * (0.82 + 0.18 * pulse) + c_core.rgb * (Lh + front * 1.1);
		a = max(a, L * 0.85);
		// 涨满：整枚白热一下
		col += (c_hot.rgb * 0.5 + c_core.rgb * L) * full;
	}
	// 外环外面一圈软光
	float halo = exp(-nv_sq((r - 0.972) / 0.035)) * (0.25 + 0.35 * fill + 0.4 * full) * clamp(appear * 4.0, 0.0, 1.0);
	col += c_body.rgb * halo;
	col *= show * gain;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a * show, 0.0, 1.0);
}
