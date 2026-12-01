// 神龙沿脊线弯曲（dragon_bend*.gdshader 共用的顶点部分，2026-11-26 化龙果实）。
// 网格是 _tasks/fruit/bake_dragon.gd 预处理过的 shenlong_bend.res：VERTEX = (s, 侧向, 向上)，s = 0 头尖 … 1 尾尖，
// 侧向 / 向上按全长归一；NORMAL 在同一坐标系（前 / 侧 / 上）；TANGENT.xyz = 磨平的法线（描边用）；UV2.x = 飘带。
// 脚本（dragon_serpent.gd）每帧把 24 节脊线点和上方向（网格节点的本地坐标）写进来；
// 这里按 Catmull-Rom 插出 s 处的位置和切线，把截面偏移贴到那一节的坐标系上。
const int SPN = 24;
uniform vec3 sp_pos[24];
uniform vec3 sp_up[24];
uniform float body_len = 10.0;
uniform float flutter = 1.0;     // 飘带抖动

// 输出：p 位置、T 朝头的切线、U 上、S = cross(T, U)
void spine_frame(float s, out vec3 p, out vec3 T, out vec3 U, out vec3 S, out vec3 K) {
	float f = clamp(s, 0.0, 1.0) * float(SPN - 1);
	int i = min(int(floor(f)), SPN - 2);
	float t = f - float(i);
	vec3 p0 = sp_pos[max(i - 1, 0)];
	vec3 p1 = sp_pos[i];
	vec3 p2 = sp_pos[i + 1];
	vec3 p3 = sp_pos[min(i + 2, SPN - 1)];
	if (i == 0) { p0 = p1 * 2.0 - p2; }
	if (i + 2 > SPN - 1) { p3 = p2 * 2.0 - p1; }
	vec3 a = -p0 + 3.0 * p1 - 3.0 * p2 + p3;
	vec3 b = 2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3;
	vec3 c = -p0 + p2;
	p = 0.5 * (2.0 * p1 + c * t + b * t * t + a * t * t * t);
	vec3 d = 0.5 * (c + 2.0 * b * t + 3.0 * a * t * t);
	float dl = max(length(d), 1e-5);
	T = -d / dl;
	// 曲率向量（指向弯心，长度 = 1/半径）：急弯里侧的截面要收一收，不然折穿
	vec3 dd = 0.5 * (2.0 * b + 6.0 * a * t);
	K = (dd - (d / dl) * dot(dd, d / dl)) / (dl * dl);
	vec3 u = mix(sp_up[i], sp_up[i + 1], t);
	u -= T * dot(u, T);
	U = u / max(length(u), 1e-5);
	S = cross(T, U);
}

// v: 网格顶点（脊线坐标）→ 本地位置；n: 法线（前 / 侧 / 上）→ 本地法线；sm 同理（磨平的法线）
vec3 bend_vertex(vec3 v, vec2 uv2, float time, inout vec3 n, inout vec3 sm) {
	vec3 p; vec3 T; vec3 U; vec3 S; vec3 K;
	spine_frame(v.x, p, T, U, S, K);
	vec3 off = v.y * S + v.z * U;
	// 飘带：顺着身子往后荡、上下抖
	if (uv2.x > 0.5) {
		float w = sin(time * 5.3 + v.x * 23.0) * 0.55 + sin(time * 8.1 - v.x * 37.0 + v.y * 9.0) * 0.45;
		off += (U * w * 0.022 + S * cos(time * 4.2 + v.x * 17.0) * 0.012 - T * 0.01) * flutter;
	}
	n = n.x * T + n.y * S + n.z * U;
	sm = sm.x * T + sm.y * S + sm.z * U;
	vec3 ow = off * body_len;
	float kl = length(K);
	if (kl > 1e-4) {
		vec3 kh = K / kl;
		float r = 0.8 / kl;                 // 里侧最多伸到弯心的八成
		if (uv2.x > 0.5) {
			// 飘带离身子远（截面上最远两米多）：急弯处整条往身上收，外侧不会被拉成长片
			ow *= clamp(1.6 / (kl * length(ow) + 1e-3), 0.3, 1.0);
		}
		float oi = dot(ow, kh);
		if (oi > 0.0) {
			float lim = r * tanh(oi / r);
			ow += kh * (lim - oi);
		}
	}
	return p + ow;
}

// 觉醒配色：偏蓝的部分（冠毛 / 鳍 / 尾焰）→ 赤焰，淡紫白的身子 → 金；按原色明暗保留花纹
vec3 aw_tint(vec3 base, vec3 hi, vec3 lo) {
	float lum = dot(base, vec3(0.3, 0.59, 0.11));
	float blue = smoothstep(0.1, 0.32, base.b - base.r);
	vec3 gold = mix(hi * vec3(0.55, 0.32, 0.12), hi * 1.08, smoothstep(0.3, 0.92, lum));
	vec3 red = mix(lo * 0.7, mix(lo, vec3(1.0, 0.42, 0.12), 0.7), smoothstep(0.35, 0.95, lum));
	return mix(gold, red, blue);
}

// 4×4 抖动阈值（渐隐 / 实体材质的透明度都走丢像素，不进透明队列）
float bayer4(vec2 fc) {
	ivec2 q = ivec2(mod(fc, 4.0));
	int k = q.x + q.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[k] + 0.5) / 16.0;
}
