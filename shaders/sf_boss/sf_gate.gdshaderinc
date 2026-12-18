// SF-BOSS 登场那道空间裂口的形状：裂口本身（sf_maw）和扒着它的两只手（sf_claw）共用，手在裂口外面的部分才知道该被挡掉。
// 坐标 = 裂口平面上的米：x 往右、y 往上、原点在正中。脚本里 se_gate.gd 的 edge_x() 和这里一致（不带锯齿）。
uniform float gap = 0.0;             // 0~1.2：撑开多大
uniform float tear = 1.0;            // 0~1：上下撕了多长
uniform float half_h = 74.0;
uniform vec2 grip = vec2(7.0, -5.0); // 左手 / 右手抓在多高
uniform float t = 0.0;

float g_h1(float n) { return fract(sin(n * 12.9898) * 4375.5453); }
float g_h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453); }
float g_saw(float x) { float i = floor(x); return mix(g_h1(i), g_h1(i + 1.0), x - i) - 0.5; }

// 这一高度上裂口的中线
float g_mid(float y) {
	return (g_saw(y * 0.055 + 7.0) * 7.0 + g_saw(y * 0.21 + 3.0) * 1.8) * smoothstep(0.0, 22.0, abs(y));
}

// 半宽：sd = −1 左沿 / 1 右沿。手抓着的那一段被额外扯开
float g_half(float y, float sd) {
	float ln = max(tear, 0.001) * half_h;
	float e = max(1.0 - (y * y) / (ln * ln), 0.0);
	float gy = sd < 0.0 ? grip.x : grip.y;
	float b = exp(-pow((y - gy) / 27.0, 2.0)) * smoothstep(0.0, 0.3, e);
	float big = (g_saw(y * 0.085 + sd * 17.0) * 15.0 + g_saw(y * 0.17 + sd * 43.0) * 7.0) * min(gap, 1.1) * (1.0 - b) * smoothstep(0.0, 0.5, e);
	float j = g_saw(y * 0.30 + sd * 31.0) + g_saw(y * 0.93 + sd * 57.0) * 0.5;
	return gap * (19.0 * pow(e, 0.75) + 17.0 * b) + max(big, -8.0 * gap) + (0.55 + j * (0.5 + 3.2 * min(gap, 1.0) * (1.0 - 0.6 * b))) * smoothstep(0.0, 0.25, e);
}

// > 0 = 在裂口里，离边多少米（横着量）
float g_in(vec2 p) {
	float ln = max(tear, 0.001) * half_h;
	if (abs(p.y) >= ln) {
		return -100.0;
	}
	float x = p.x - g_mid(p.y);
	return x < 0.0 ? g_half(p.y, -1.0) + x : g_half(p.y, 1.0) - x;
}
