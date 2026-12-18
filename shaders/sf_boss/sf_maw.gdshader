// SF-BOSS 登场：黑洞裂开以后的那道空间裂口（竖着的面片，se_gate.gd）。负责人 2026-12-16：「裂缝要有打开但是又被阻挡的感觉，不要一下撕开」——
// 挡着它的是这片空间自己的「网」：青蓝的一张经纬网和十几根绷在两边之间的筋，越撑越长、越细、越抖，snap 往上走就一根根崩断缩回去。
// 外：白炽的锯齿断口 + 一丝丝流的紫光带；里：有纵深的另一边，深处一只金瞳的眼（视线和更深的平面求交，有视差）从缝里看出来。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/sf_boss/sf_gate.gdshaderinc"

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform bool lite = false;
uniform float half_s = 110.0;        // 面片半宽（米）
uniform float power = 1.0;
uniform float strain = 0.0;          // 绷得多紧：筋更亮更抖
uniform float snap = 0.0;            // 0 → 1：筋崩断了多少
uniform float eye_k = 0.0;           // 里面那只眼来了多少
uniform float lid = 1.0;             // 1 睁 0 闭
uniform vec2 look = vec2(0.0);       // 瞳孔偏哪（−1~1）
uniform vec3 c_ink : source_color = vec3(0.040, 0.018, 0.13);
uniform vec3 c_vio : source_color = vec3(0.42, 0.22, 1.0);
uniform vec3 c_mag : source_color = vec3(0.90, 0.28, 1.0);
uniform vec3 c_pink : source_color = vec3(1.0, 0.62, 0.90);
uniform vec3 c_net : source_color = vec3(0.30, 0.78, 1.0);
uniform vec3 c_gold : source_color = vec3(1.0, 0.72, 0.16);

varying vec3 v_l;
varying vec3 v_c;

void vertex() {
	v_l = VERTEX;                                                  // 面片 2×2，节点缩放 = half_s
	v_c = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_l.xy * half_s;
	vec3 cam = v_c * half_s;
	float ln = max(tear, 0.001) * half_h;
	float din = g_in(p);
	float ey = clamp(1.0 - abs(p.y) / ln, 0.0, 1.0);
	vec3 hot = vec3(1.0, 0.90, 1.0);
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (din <= 0.0) {
		// ---------- 外面 ----------
		float over = max(abs(p.y) - ln, 0.0);
		float x = p.x - g_mid(clamp(p.y, -ln, ln));
		float dx = over > 0.0 ? abs(x) : -din;
		float d = length(vec2(dx * mix(0.55, 1.0, ey), over * 0.8));
		float w = 2.6 + 9.0 * min(gap, 1.0) * ey + 5.0 * strain * ey;
		float body = exp(-d / w);
		if (body < 0.015) {
			discard;
		}
		float sd = sign(x);
		// 一丝丝顺着断口流，越靠近手越往外拽
		float fa = texture(nz_a, vec2(p.y * 0.009 - t * 0.05, d * 0.055 + sd * 0.3)).r;
		float fb = texture(nz_b, vec2(p.y * 0.005 + t * 0.07 * sd, d * 0.16 - p.y * 0.002)).r;
		float silk = 0.25 + 1.2 * smoothstep(0.32, 0.72, fb) * (0.5 + fa);
		col = mix(c_vio * 0.5, mix(c_vio, c_mag, 0.7), body) * body * silk * 1.5;
		col = mix(col, c_pink * 1.1, exp(-d / (0.16 * w)) * 0.75);
		// 空间被扯出来的褶：细等高线
		float cn = 0.5 + 0.5 * sin(d * 2.3 - t * 5.0 + sin(p.y * 0.12) * 1.6);
		col += mix(c_net, c_pink, body) * pow(cn, 8.0) * body * (0.16 + 0.5 * strain) * smoothstep(0.35, 0.62, fa);
		col += vec3(exp(-abs(d - 0.5) * 1.3), exp(-d * 1.7), exp(-d * 1.1)) * hot * (0.9 + 0.5 * fa);
		a = clamp(body * 0.85, 0.0, 0.9);
		col += c_ink * 0.5 * a;
	} else {
		// ---------- 里面 ----------
		vec3 rd = normalize(v_l * half_s - cam);
		float k1 = -(cam.z + 70.0) / min(rd.z, -0.05);
		vec2 q = (cam + rd * k1).xy;                                  // 七十米深处
		float k2 = -(cam.z + 240.0) / min(rd.z, -0.05);
		vec2 q2 = (cam + rd * k2).xy;                                 // 更深
		float rr = length(q2);
		float an = atan(q2.y, q2.x) / 6.2831853;
		float n1 = texture(nz_a, q2 * 0.0016 + vec2(t * 0.006, 0.0)).r;
		float n2 = texture(nz_b, q2 * 0.0030 - vec2(t * 0.010, n1 * 0.12)).r;
		float ray = texture(nz_a, vec2(an * 5.0, 0.2 - t * 0.05 + log(rr + 20.0) * 0.35)).r;
		float core = exp(-rr / 46.0);
		col = c_ink * (0.5 + 0.9 * n1);
		col += mix(c_vio * 0.5, c_mag * 0.6, n1) * pow(smoothstep(0.44, 0.85, n2), 2.0) * 0.55;
		col += mix(c_vio, c_mag, 0.5) * core * 0.55;
		col += mix(c_vio, c_pink, core) * pow(smoothstep(0.48, 0.85, ray), 1.5) * (0.05 + 0.85 * core);
		vec2 sg = q2 * 0.085;
		vec2 si = floor(sg);
		float sh = g_h2(si);
		col += vec3(0.85, 0.88, 1.0) * step(0.80, sh) * smoothstep(0.16, 0.0, length(fract(sg) - 0.5 - (vec2(g_h2(si + 3.0), g_h2(si + 8.0)) - 0.5) * 0.6)) * 0.9;
		// 那只眼：金虹膜、黑竖瞳，上下眼睑两道弧
		if (eye_k > 0.01) {
			float er = 25.0 * (0.55 + 0.45 * eye_k);
			vec2 e = q / er;
			float el = length(e);
			float yu = 0.62 * (1.0 - 0.34 * e.x * e.x) * lid;
			float yd = 0.56 * (1.0 - 0.34 * e.x * e.x) * lid;
			float ld = max(e.y - yu, -e.y - yd);
			ld = max(ld, (abs(e.x) - 1.55) * 0.4);
			vec3 gl = mix(c_gold, c_mag, 0.55);
			col += gl * exp(-max(el - 0.7, 0.0) * 2.6) * 0.55 * eye_k;
			if (ld < 0.0) {
				vec2 ic = e - look * vec2(0.62, 0.16);
				float r = length(ic);
				float ia = atan(ic.y, ic.x) / 6.2831853;
				float f1 = texture(nz_b, vec2(ia * 9.0, r * 0.3 - t * 0.04)).r;
				float f2 = texture(nz_a, vec2(ia * 21.0, r * 0.2)).r;
				float spoke = smoothstep(0.35, 0.8, f1 * 0.65 + f2 * 0.5);
				vec3 ec = c_ink * 0.7 + c_vio * 0.12 + c_mag * 0.35 * pow(smoothstep(0.5, 0.9, f2), 3.0);
				vec3 iris = mix(vec3(0.75, 0.20, 0.05), c_gold, smoothstep(0.62, 0.15, r)) * (0.45 + 0.85 * spoke) + vec3(1.0, 0.95, 0.7) * exp(-r * 5.0) * 0.8;
				ec = mix(ec, iris, smoothstep(0.64, 0.61, r));
				ec += c_gold * exp(-abs(r - 0.62) * 30.0) * 0.8;
				float pw = 0.115 * (1.0 - pow(min(abs(ic.y) / 0.56, 1.0), 1.7));
				ec = mix(ec, vec3(0.01, 0.0, 0.02), smoothstep(0.012, -0.012, abs(ic.x) - pw) * step(abs(ic.y), 0.56));
				ec *= mix(0.35, 1.0, smoothstep(0.0, 0.22, yu - e.y));
				col = mix(col, ec, eye_k * smoothstep(0.0, -0.02, ld));
			}
			col += mix(c_gold, c_pink, 0.4) * exp(-abs(ld) * 26.0) * smoothstep(1.6, 1.1, abs(e.x)) * 0.9 * eye_k;
		}
		// ---------- 挡着它的网 ----------
		float x = p.x - g_mid(p.y);
		float hw = max(x < 0.0 ? g_half(p.y, -1.0) : g_half(p.y, 1.0), 0.05);
		float u = x / hw;                                            // −1~1：跟着裂口一起被扯宽
		float aa = fwidth(p.y) * 1.2;
		float net_on = (1.0 - smoothstep(0.35, 1.0, snap)) * smoothstep(0.03, 0.12, gap);
		if (net_on > 0.0) {
			float shake = sin(t * 47.0 + p.y * 0.8) * 0.25 * strain;
			float gy = abs(fract(p.y / 6.4 + 0.5 + shake * 0.04 + 0.10 * cos(u * 1.57) * sin(t * 2.0 + floor(p.y / 6.4))) - 0.5) * 6.4;
			float gu = abs(fract(u * 3.0 + 0.5) - 0.5) / 3.0 * hw;
			float tile = g_h2(vec2(floor(u * 3.0 + 0.5), floor(p.y / 6.4 + 0.5)));
			float live = step(snap * 1.15, tile + 0.05);
			float lnk = (smoothstep(0.22 + aa, 0.05, gy) + smoothstep(0.22 + aa, 0.05, gu)) * (0.25 + 0.75 * tile);
			col += c_net * lnk * live * (0.28 + 0.75 * strain) * net_on;
			col += c_net * live * step(0.72, tile) * (0.05 + 0.14 * strain) * net_on;       // 有几格是亮着的玻璃
		}
		// 筋：两头粗中间细，抖；断了就往两边缩
		float row = floor(p.y / 8.5);
		for (float k = -1.0; k <= 1.0; k += 1.0) {
			float i = row + k;
			float h = g_h1(i + 51.0);
			float yl = (i + 0.5) * 8.5 + (g_h1(i + 11.0) - 0.5) * 9.0;
			float yr = (i + 0.5) * 8.5 + (g_h1(i + 23.0) - 0.5) * 9.0;
			float cut = smoothstep(h * 0.86, h * 0.86 + 0.14, snap);
			float hum = sin(t * (60.0 + h * 40.0) + h * 20.0) * (1.0 - u * u) * 0.75 * strain * (1.0 - cut);
			float wav = sin(u * 9.0 + t * 30.0) * 1.8 * cut * (1.0 - cut);
			float dy = abs(p.y - mix(yl, yr, u * 0.5 + 0.5) - hum - wav);
			float th = (0.22 + 1.25 * pow(abs(u), 3.0)) * (0.7 + 0.6 * h) / (1.0 + gap * 0.5);
			float on = smoothstep(cut - 0.06, cut + 0.02, abs(u) + 0.001) * smoothstep(0.02, 0.10, gap) * smoothstep(0.0, 0.16, ey);
			float s = smoothstep(th + aa, th * 0.35, dy) * on;
			col = mix(col, mix(c_net * 1.1, hot, 0.35 + 0.5 * strain), s * 0.92);
			col += c_net * exp(-dy * 0.9) * on * (0.10 + 0.40 * strain);
		}
		// 断面：厚度 + 白炽的边
		float ct = g_h2(vec2(floor(p.y * 0.35), step(0.0, x)));
		float tk = (0.6 + 2.4 * min(gap, 1.0)) * (0.5 + ct) * ey;
		col = mix(mix(c_mag, c_pink, 0.5) * (0.5 + 0.7 * ct), col, smoothstep(tk * 0.6, tk, din));
		col += hot * (exp(-din * 1.5) * 1.2) + mix(c_vio, c_mag, 0.5) * exp(-din * 0.22) * 0.35;
		a = 1.0;
	}
	float ed = smoothstep(half_s, half_s * 0.82, max(abs(p.x), abs(p.y)));
	ALBEDO = col * power * ed;
	ALPHA = a * min(power, 1.0) * ed;
}
