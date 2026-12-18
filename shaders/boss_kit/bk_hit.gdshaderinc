// Boss 受击（2026-12-16，负责人：「攻击boss的时候，闪白效果太严重了，不要这种受击的表现，太不优雅美观了」）。
// 不再整身闪：反应只出在打中的那一块 —— 从命中点裂开一片晶裂纹（细亮线、外面一道深色勾边），一圈细波纹贴着身子荡出去，收掉；
// 整个身子只有轮廓边上柔和地亮一点（flash 由脚本平滑过，连打时稳稳地亮着、不频闪）。
// 用法：本体着色器 #include 它，fragment 里 vec4 h = bk_hit(世界坐标, 世界法线); c = c * (1.0 - h.a) + h.rgb;
// 参数由 scripts/boss_kit/bk_hit.gd 写，谁都别手写。裂纹投在「朝着出手的人」的平面上算，身子多鼓、命中点埋多深都看得见。
uniform int bh_n = 0;                    // 现在有几处（0 = 整段跳过）
uniform vec4 bh_p[4];                    // xyz 命中点（世界），w 裂纹铺多大（米）
uniform vec4 bh_d[4];                    // xyz 朝出手的人，w 走到哪了 0~1
uniform vec4 bh_s[4];                    // x 轻重 0~1，y 种子
uniform vec3 bh_hot : source_color = vec3(1.0, 0.95, 0.80);      // 裂纹芯子
uniform vec3 bh_col : source_color = vec3(1.0, 0.68, 0.22);      // 裂纹外头的光 / 波纹
uniform vec3 bh_ink : source_color = vec3(0.16, 0.02, 0.22);     // 勾边

vec2 bh_h2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// 碎玻璃：x 离最近的裂纹多远，y 这一块的随机数
vec2 bh_shard(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = bh_h2(n + g);
			float d = length(g + o * 0.86 + 0.07 - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = o.x;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(d2 - d1, id);
}

vec4 bk_hit(vec3 wp, vec3 wn) {
	vec3 add = vec3(0.0);
	float occ = 0.0;
	for (int i = 0; i < bh_n; i++) {
		vec3 q = wp - bh_p[i].xyz;
		float rad = bh_p[i].w;
		vec3 d = bh_d[i].xyz;
		float al = dot(q, d);
		vec3 v = q - d * al;
		float r = length(v) / rad;
		if (r > 1.05 || abs(al) > rad * 1.8) {
			continue;
		}
		float k = bh_d[i].w;
		float pw = bh_s[i].x;
		float face = smoothstep(0.02, 0.35, dot(wn, d)) * (1.0 - smoothstep(1.1, 1.8, abs(al) / rad));
		float e = 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k);       // 先快后慢地铺开
		float fade = 1.0 - smoothstep(0.3, 1.0, k);
		vec3 t1 = normalize(cross(d, abs(d.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec2 u = vec2(dot(v, t1), dot(v, cross(d, t1))) / rad;
		// 往外裂：离中心越远块越大（中间碎、外头疏）
		vec2 sh = bh_shard(u / (0.45 + r) * 3.6 + bh_s[i].y);
		float reach = 1.0 - smoothstep(e * 0.82 - 0.05, e * 0.82, r + (sh.y - 0.5) * 0.22);
		float thin = (1.0 - r) * (0.6 + 0.4 * pw);
		float w = 0.12 * thin * (1.0 - 0.6 * k);
		float aa = fwidth(sh.x) + 0.004;
		float line = (1.0 - smoothstep(w, w + aa, sh.x)) * reach * step(0.012, w);
		float ink = (1.0 - smoothstep(w * 2.4, w * 2.4 + aa * 2.0, sh.x)) * reach;
		float halo = exp(-sh.x * 9.0) * reach * thin;
		// 一块块晶面各自反一下光，外圈一条细波纹
		float facet = step(0.62, sh.y) * reach * (1.0 - r) * (1.0 - smoothstep(0.1, 0.6, k));
		float rw = 0.014 + 0.02 * (1.0 - k);
		float ring = (1.0 - smoothstep(rw * 0.4, rw, abs(r - e * 0.96))) * (0.35 + 0.65 * sh.y);
		float a = fade * face * (0.65 + 0.35 * pw);
		add += (mix(bh_col, bh_hot, clamp(1.15 - r * 1.3, 0.0, 1.0)) * line
				+ bh_col * (halo * 0.5 + facet * 0.34 + ring * 0.7)) * a;
		occ = max(occ, max(max(ink * 0.62, line), ring * 0.5) * a);
	}
	return vec4(min(add, vec3(1.05)), occ);
}
