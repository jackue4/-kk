// 网点半透明（CL-02）：挡在镜头和主角之间、或者和主角叠在一起的东西，变成一片看得穿的小圆点。
// k = 几成（0 原样 → 1 只剩小点）。只放在「看穿版」的着色器里：平时的版本没有 discard，手机不吃亏
float see_gap(float h) { return max(4.0, round(h / 216.0)); }      // 网点间距（像素）：1080p 是 5
// 边上的点大一点，轮廓还认得出是什么（e = 法线和视线夹角的余弦）
float see_edge(float k, float e) { return k * mix(0.80, 1.0, smoothstep(0.05, 0.55, e)); }
bool see_cut(vec2 frag, float h, float k) {
	float g = see_gap(h);
	vec2 q = (floor(mod(frag, g)) + 0.5) / g - 0.5;
	return length(q) > mix(0.76, 0.33, k);
}
// 楼正透着的时候（CL-03，k = 楼几成）：挂在墙上的招牌、空调、雨篷跟着透，口子比上面那条宽得多
float see_wide(vec3 w, vec3 cam, vec4 p, float k) {
	if (k <= 0.0) { return 0.0; }
	vec3 d = p.xyz - cam;
	float n = max(length(d), 0.1);
	vec3 e = w - cam;
	float t = dot(e, d) / n;
	float r = 0.4 + 0.75 * max(t, 0.0);
	float foot = cam.y + d.y / n * min(t, n) - 0.95 * min(t / n, 1.0) - w.y;      // 比「镜头 → 脚」这条线低的（花箱、栏杆）挡不着
	return k * (1.0 - smoothstep(r * 0.7, r * 1.15, length(e - d / n * t))) * (1.0 - smoothstep(-0.2, 0.6, t - n)) * (1.0 - smoothstep(-0.1, 0.1, foot));
}
// 一条从镜头到主角胸口的锥形通道：w 在里面几成（固定摆设、树按像素算）
float see_tube(vec3 w, vec3 cam, vec4 p) {
	vec3 d = p.xyz - cam;
	float n = max(length(d), 0.1);
	float t = dot(w - cam, d) / (n * n);
	float r = mix(0.30, 1.35, clamp(t, 0.0, 1.0));
	float o = length(w - cam - d * clamp(t, 0.0, 1.0));
	return p.w * (1.0 - smoothstep(r * 0.72, r, o)) * step(t, 1.0 + 0.35 / n);
}
