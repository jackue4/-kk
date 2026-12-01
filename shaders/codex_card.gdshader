shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 图鉴古卷 · 卡（2026-11-30，scripts/inherit/codex_book.gd）。三种用法（mode）：
//   0 = 嵌在书页上的卡：一块单位面片按 slot 摆到纸面坐标里（face = -1 是纸背面那一页），跟着纸一起弯（codex_bend），受案头的灯；
//       卡面是亮面：灯在上面有一点高光，天 / 神阶另有一层随视角走色的箔光（holo），hot = 指着 / 刚放回去时亮一下。
//   1 = 卡底下落在纸上的影（圆角、软边；卡抬起来时影子散开变淡）。
//   2 = 拿到眼前把玩的那张：不弯、不受案头的灯，朝向一变箔光 / 彩箔就走（小丑牌那种）；背面不画（另有一张卡背面片）。
//   3 = 把玩那张卡的侧边（几层叠起来当厚度）：只取卡形，填纸芯色。
//   4 = 新卡落进卡位那一下的墨晕：本阶的颜色在宣纸上洇开一圈又淡掉（面片 = 卡身的 2.3 倍，贴在纸上跟着弯；ring = 散开了多少）。
// 新卡入册（2026-11-30，mode 0）：ent < 1 = 卡还在半空里往外凝（从卡心往外、前沿被噪声咬碎，前沿一道本阶颜色 ent_col 的光，刚凝出来的地方还烫着）；
//   tilt = 绕长边歪着多少、grow = 放大多少（落位前在半空里摆，落下来摆正）。
// 卡面的图 = 小离屏视口里画的真卡（inherit_card.gd；预乘透明），cell = 图集里哪一格。

#include "res://shaders/codex_bend.gdshaderinc"

uniform sampler2D tex : filter_linear, repeat_disable;
uniform vec4 cell = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 slot = vec4(1.5, 0.0, 0.9, 1.35);     // xy = 中心（离书脊多远、沿书脊），zw = 宽高
uniform float face = 1.0;
uniform float lift = 0.012;
uniform int mode = 0;
uniform float holo = 0.0;
uniform float hot = 0.0;
uniform float dim = 0.0;
uniform float alpha = 1.0;
uniform float soft = 0.2;                          // 影子的软边（占面片的比例）
uniform float t = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float ent = 1.0;
uniform vec3 ent_col = vec3(1.0, 0.82, 0.45);
uniform float tilt = 0.0;
uniform float grow = 1.0;
uniform float ring = 0.0;

varying vec3 v_wp;
varying vec3 v_wn;

void vertex() {
	float ca = cos(tilt);
	float sa = sin(tilt);
	float dx = VERTEX.x * slot.z * grow;
	vec3 p = vec3(slot.x + dx * ca * face, (lift + dx * sa) * face, slot.y + VERTEX.z * slot.w * grow);
	vec3 n = vec3(0.0, 1.0, 0.0);
	vec3 q = p;
	if (mode < 2 || mode == 4) {
		q = codex_bend(p, n);      // 拿在眼前的那张（2 / 3）不在书上，不弯
		n = normalize(n * ca - vec3(n.y, -n.x, 0.0) * sa);
	}
	VERTEX = q;
	v_wp = (MODEL_MATRIX * vec4(q, 1.0)).xyz;
	v_wn = (MODEL_MATRIX * vec4(n * face, 0.0)).xyz;
}

void fragment() {
	if (mode == 4) {
		// 墨晕：卡身那个圆角方块往外的距离 sd；墨的前沿一路往外走，被纸纤维咬得不齐，颜料被水推到前沿上（里面淡、前沿一道深一点的水线），整片慢慢淡掉
		vec2 q = (UV - 0.5) * 2.0;
		vec2 dd = abs(q) - vec2(0.435 - 0.07);
		float sd = length(max(dd, vec2(0.0))) + min(max(dd.x, dd.y), 0.0) - 0.07;
		float nz = texture(noise_tex, UV * vec2(2.3, 3.0) + vec2(0.21, 0.63)).r;
		float nz2 = texture(noise_tex, UV * vec2(7.0, 9.0) + vec2(0.57, 0.13)).r;
		float front = ring * 0.44 + (nz - 0.5) * 0.11 * (0.35 + ring);
		float fade = (1.0 - ring) * (1.0 - ring);
		float inside = step(0.0, sd) * (1.0 - smoothstep(front - 0.012, front + 0.006, sd));
		float wash = pow(clamp(sd / max(front, 0.001), 0.0, 1.0), 1.6) * inside;
		float ex = (sd - front + 0.01) / (0.012 + 0.016 * ring);
		float edge = exp(-ex * ex) * step(0.0, sd);
		float a = (wash * 0.44 + edge * 0.6) * sqrt(fade) * (1.0 - smoothstep(0.7, 1.0, ring)) * (0.75 + 0.5 * nz2);
		// 刚落下那一下：贴着卡边一圈暖光（卡托的金线被照亮）
		float glow = exp(-max(sd, 0.0) * 24.0) * step(0.0, sd) * (1.0 - smoothstep(0.0, 0.5, ring));
		vec3 lit = codex_lit(v_wp, normalize(v_wn), TIME);
		vec3 col = mix(ent_col * 0.6 * (0.5 + 0.6 * lit), vec3(1.0, 0.9, 0.62), glow);
		ALBEDO = to_out(col);
		ALPHA = clamp(a + glow * 0.75, 0.0, 1.0) * alpha * (1.0 - smoothstep(0.84, 1.0, max(abs(q.x), abs(q.y))));
	} else if (mode == 1) {
		// 影：圆角方块的软边
		vec2 d = abs(UV - 0.5) * 2.0;
		vec2 e = max(d - vec2(1.0 - soft * 2.0), vec2(0.0)) / (soft * 2.0);
		float a = 1.0 - smoothstep(0.0, 1.0, length(e));
		ALBEDO = to_out(vec3(0.1, 0.055, 0.03));
		ALPHA = a * a * alpha;
	} else {
		vec2 cuv = cell.xy + clamp(UV, vec2(0.002), vec2(0.998)) * cell.zw;
		vec4 c = texture(tex, cuv);
		vec3 rgb = c.rgb / max(c.a, 0.004);
		float body = smoothstep(0.5, 0.95, c.a);
		vec3 n = normalize(v_wn);
		float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
		if (mode == 3) {
			rgb = vec3(0.5, 0.36, 0.2) * (0.75 + 0.4 * lum);
			ALBEDO = to_out(rgb * (1.0 - dim));
			ALPHA = step(0.6, c.a) * alpha;
		} else if (mode == 2) {
			if (!FRONT_FACING) {
				discard;
			}
			vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
			// 一道随朝向扫过去的箔光
			float bx = (UV.x - 0.5) * 0.9 + (UV.y - 0.5) * 0.42 - nv.x * 1.9 + nv.y * 0.6;
			rgb += vec3(1.0, 0.96, 0.88) * exp(-bx * bx * 22.0) * (0.1 + 0.42 * lum) * body;
			if (holo > 0.003) {
				float band = (UV.x * 0.9 + UV.y * 0.6) * 1.6 - nv.x * 2.8 + nv.y * 1.6 + t * 0.05;
				vec3 ir = 0.5 + 0.5 * cos(6.2831853 * (band + vec3(0.0, 0.33, 0.67)));
				rgb = mix(rgb, rgb * (0.66 + 0.74 * ir), holo * 0.34 * body);
				rgb += ir * holo * 0.09 * smoothstep(0.3, 0.9, lum) * body;
			}
			// 侧过去的时候略暗（像真的一张硬卡）
			rgb *= 0.74 + 0.26 * smoothstep(0.0, 0.85, nv.z);
			rgb += vec3(1.0, 0.92, 0.75) * hot * 0.3 * body;
			ALBEDO = to_out(rgb * (1.0 - dim));
			ALPHA = c.a * alpha;
		} else {
			vec3 lit = codex_lit(v_wp, n, TIME);
			// 暗处别把卡压得太死（卡面自己有点「釉」）
			rgb *= min(lit, vec3(1.25)) * 0.88 + 0.1;
			float sp = codex_spec(v_wp, n, CAMERA_POSITION_WORLD, 46.0);
			rgb += vec3(1.0, 0.9, 0.7) * sp * 0.34 * body;
			if (holo > 0.003) {
				vec3 v = normalize(CAMERA_POSITION_WORLD - v_wp);
				float band = dot(v_wp.xz, vec2(0.42, 0.26)) + dot(n, v) * 2.4 + v.x * 1.8 + t * 0.04;
				vec3 ir = 0.5 + 0.5 * cos(6.2831853 * (band + vec3(0.0, 0.33, 0.67)));
				rgb = mix(rgb, rgb * (0.7 + 0.66 * ir), holo * 0.3 * body);
				rgb += ir * holo * 0.07 * smoothstep(0.3, 0.9, lum) * body;
			}
			rgb += vec3(1.0, 0.9, 0.7) * hot * 0.22 * body;
			float a_ent = 1.0;
			if (ent < 0.999) {
				float nz = texture(noise_tex, UV * vec2(1.3, 1.8) + vec2(0.37, 0.11)).r;
				float dc = length((UV - 0.5) * vec2(1.0, 1.4)) / 0.86;
				float th = nz * 0.45 + dc * 0.55;
				float e = ent * 1.5 - 0.14;
				float m = smoothstep(th - 0.015, th + 0.015, e);
				float rx = (e - th) / 0.05;
				float rim = exp(-rx * rx);
				float heat = (1.0 - smoothstep(0.0, 0.32, e - th)) * m;
				rgb = mix(rgb, mix(ent_col, vec3(1.0), 0.45) * (0.9 + 0.5 * lum), heat * 0.75);
				rgb += mix(ent_col, vec3(1.0, 0.96, 0.88), 0.5) * rim * 0.9;
				a_ent = clamp(max(m, rim * 0.8), 0.0, 1.0);
			}
			ALBEDO = to_out(rgb * (1.0 - dim));
			ALPHA = c.a * alpha * a_ent;
		}
	}
}
