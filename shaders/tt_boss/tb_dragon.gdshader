// TB-01 东京铁塔 Boss「烛阴」的龙身（scripts/tt_boss/tb_dragon.gd）。不受光照：自己按太阳方向硬切三档明暗（跟关卡的三渲二一个调子），
// 所以两档渲染器 / 白天黑夜看到的都是同一条龙。一份材质管三个面（龙身 / 金件 / 晶体）：金、品红按贴图颜色认。
//   · 金件的硬高光 + 逆光一圈火色轮廓光；
//   · thr_*：喉火 —— 吐息 / 光炮之前，一截白热从胸口沿脖子爬到嘴（看得懂的出招信号）；
//   · heat：三阶「瞑夜」—— 金件 / 品红件烧成白金、往头的方向一格格流动，红甲的缝里亮起余烬；
//   · flash：挨着打，轮廓边亮一点；打中的地方裂一片（bk_hit.gdshaderinc，2026-12-16 起不再整身闪白）；
//   · burn：击败 —— 从尾到头一块块烧成余烬（按贴图格子碎掉，不是淡出）。
// VERTEX 是蒙皮后的模型坐标（厘米：骨架上面那层节点缩了 0.01），thr_a / thr_b / burn_z* 都按这个坐标给。
shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://shaders/boss_kit/bk_hit.gdshaderinc"

uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.35, 0.8, 0.45);
uniform vec3 lit_col : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 shade_col : source_color = vec3(0.5, 0.4, 0.66);
uniform vec3 rim_col : source_color = vec3(1.0, 0.56, 0.2);
uniform float rim_k = 0.7;
uniform float heat = 0.0;
uniform vec3 hot_core : source_color = vec3(1.0, 0.97, 0.82);
uniform vec3 hot_body : source_color = vec3(1.0, 0.66, 0.14);
uniform vec3 ember : source_color = vec3(1.0, 0.3, 0.08);
uniform float flash = 0.0;
uniform vec3 thr_a = vec3(0.0, 150.0, -30.0);
uniform vec3 thr_b = vec3(0.0, 190.0, -160.0);
uniform float thr_r = 34.0;
uniform float thr_k = 0.0;
uniform float burn = 0.0;
uniform float burn_z0 = 230.0;      // 尾
uniform float burn_z1 = -190.0;     // 头
uniform float t = 0.0;

varying vec3 v_wn;
varying vec3 v_lp;

float ih(ivec2 p) {
	uint n = uint(p.x) * 1973u + uint(p.y) * 9277u + 26699u;
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / 2147483647.0;
}

void vertex() {
	v_lp = VERTEX;
	v_wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec4 tx = texture(tex, UV);
	if (tx.a < 0.5) {
		discard;
	}
	// 击败：按贴图格子（8 像素一块）从尾到头烧掉
	ivec2 cell = ivec2(floor(UV * vec2(32.0, 64.0)));
	float cn = ih(cell);
	float bz = clamp((v_lp.z - burn_z1) / (burn_z0 - burn_z1), 0.0, 1.0);      // 1 尾 → 0 头
	float front = burn * 1.45 - (1.0 - bz) - cn * 0.22;
	if (burn > 0.001 && front > 0.2) {
		discard;
	}
	vec3 n = normalize(v_wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 sd = normalize(sun_dir);
	float nl = dot(n, sd);
	float tone = nl > 0.14 ? 1.0 : (nl > -0.06 ? 0.5 : 0.0);
	vec3 base = tx.rgb;
	vec3 c = base * mix(shade_col, lit_col, tone);
	float gold = step(0.5, base.r) * step(0.3, base.g) * step(base.b, base.g * 0.8);
	float mag = step(0.3, base.r) * step(base.g, base.b * 0.75) * step(0.25, base.b);
	// 金件的硬高光
	float spec = dot(n, normalize(sd + vw));
	if (gold > 0.5 && spec > 0.95) {
		c = mix(c, vec3(1.0, 0.97, 0.84), 0.75);
	}
	// 逆光的一圈火色（只在暗面那一侧的轮廓上）
	float nv = 1.0 - clamp(dot(n, vw), 0.0, 1.0);
	if (nv > 0.7 && nl < 0.3) {
		c += rim_col * rim_k * (nv > 0.86 ? 1.0 : 0.5);
	}
	// 三阶：金 / 品红烧成白金，往头流；红甲缝里的余烬
	if (heat > 0.001) {
		float flow = fract(v_lp.z * 0.012 + t * 0.9 + cn * 0.35);
		vec3 hc = flow < 0.28 ? hot_core : hot_body;
		float em = max(gold, mag);
		c = mix(c, hc, em * heat * 0.92);
		float seam = step(1.0 - 0.16 * heat, ih(cell + ivec2(int(floor(t * 3.0 + cn * 5.0)), 7)));
		c = mix(c, ember, (1.0 - em) * seam * step(base.r + base.g + base.b, 0.75));
		c += ember * heat * 0.1;
	}
	// 喉火
	if (thr_k > 0.001) {
		vec3 ab = thr_b - thr_a;
		float u = clamp(dot(v_lp - thr_a, ab) / max(dot(ab, ab), 1.0), 0.0, 1.0);
		float d = length(v_lp - (thr_a + ab * u));
		float reach = thr_k * 1.15;
		if (d < thr_r && u < reach) {
			float k = (reach - u) < 0.12 ? 1.0 : (d < thr_r * 0.55 ? 0.85 : 0.5);
			c = mix(c, (reach - u) < 0.12 || d < thr_r * 0.4 ? hot_core : hot_body, k);
		}
	}
	// 烧到的那条边：白金 → 橙
	if (burn > 0.001 && front > 0.0) {
		c = front > 0.1 ? hot_core : hot_body;
	}
	// 受击：轮廓边亮一点，打中的地方裂一片
	c += bh_col * pow(nv, 3.0) * flash * 0.45;
	if (bh_n > 0) {
		vec4 h = bk_hit((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, n);
		c = c * (1.0 - h.a) + h.rgb;
	}
	ALBEDO = c;
}
