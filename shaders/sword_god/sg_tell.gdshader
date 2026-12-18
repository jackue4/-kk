// 出招提示：一圈红标从外面缩进来，缩到跟里面那圈细环重合的一瞬 = 这一下落下来。k 0 → 1；heavy 1 = 格不住的红招（外圈更厚、四个尖角、里面一个叉）。
// 始终正对镜头、压在人物上面画；离得远也不会小到看不见（顶点里按距离放大）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float k = 0.0;
uniform float heavy = 0.0;
uniform float done = 0.0;          // 缩到位以后闪一下
uniform float gold = 0.0;          // 弹反黄圈：外圈整圈、更粗；缩过 win 以后里圈变白、中间亮 = 现在按
uniform float win = 0.8;
uniform vec4 col : source_color = vec4(1.0, 0.10, 0.14, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.86, 0.80, 1.0);
void vertex() {
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float s = length(MODEL_MATRIX[0].xyz) * max(1.0, -c.z / 16.0);
	c.xyz += normalize(-c.xyz) * min(3.0, -c.z * 0.3);
	c.xy += VERTEX.xy * s;
	POSITION = PROJECTION_MATRIX * c;
}
float ring(float r, float at, float w) { return smoothstep(w, w * 0.25, abs(r - at)); }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float an = atan(p.y, p.x);
	const float R0 = 0.30;
	float e = k * k * (2.0 - k);                                    // 越到后面缩得越快
	float at = mix(0.94, R0, clamp(e, 0.0, 1.0));
	float w = mix(mix(0.034, 0.060, heavy), 0.075, gold) * mix(1.0, 0.75, k);
	float now_k = gold * smoothstep(win - 0.04, win, k);
	float in_ = smoothstep(0.0, 0.10, k);
	// 外圈：断成几段、慢慢转
	float seg = mix(mix(1.0, smoothstep(0.10, 0.16, abs(sin(an * 2.0 + k * 1.4 + 0.785))), 0.85), 1.0, gold);
	float o = ring(r, at, w) * seg * in_;
	float trail = smoothstep(at + 0.26, at, r) * step(at, r) * 0.22 * in_;
	// 里圈：目标环
	float i = ring(r, R0, mix(0.016, 0.030, gold) + 0.02 * now_k) * (0.35 + 0.65 * k) * in_;
	// 黄圈：四个小刻度指着中心；到时候中间一团亮
	float tick = 0.0;
	if (gold > 0.5) {
		vec2 q = abs(p);
		float m = min(q.x, q.y);
		float mx = max(q.x, q.y);
		tick = smoothstep(0.022, 0.008, m) * step(at + 0.03, mx) * (1.0 - smoothstep(at + 0.13, at + 0.15, mx)) * in_;
		i += exp(-r * r * 30.0) * now_k * 0.8;
	}
	// 红招：四个朝里的尖角 + 中间一个斜叉
	float pk = 0.0;
	if (heavy > 0.5) {
		vec2 q = abs(p);
		float m = min(q.x, q.y);
		float mx = max(q.x, q.y);
		pk = smoothstep(0.014, 0.0, m - (mx - at - 0.02) * 0.30) * step(at + 0.02, mx) * (1.0 - smoothstep(at + 0.14, at + 0.16, mx));
		vec2 c = vec2(p.x + p.y, p.x - p.y) * 0.7071;
		float x = min(abs(c.x), abs(c.y));
		pk += smoothstep(0.030, 0.012, x) * (1.0 - smoothstep(0.13, 0.17, r)) * smoothstep(0.15, 0.4, k);
	}
	float fl = done * (exp(-abs(r - R0 - done * 0.2) * 26.0) * 1.6 * (1.0 - done));
	float a = clamp(o + i + pk + fl + tick, 0.0, 1.0) * (1.0 - step(0.999, done));
	float keep = 1.0 - step(0.001, done);
	a = mix(clamp(fl, 0.0, 1.0), a, keep);
	vec3 c = mix(col.rgb, hot.rgb, clamp(smoothstep(w * 0.5, 0.0, abs(r - at)) * 0.75 * keep + fl + now_k * smoothstep(0.42, 0.2, r), 0.0, 1.0));
	ALBEDO = c * a * 1.15 + col.rgb * trail * keep;
	ALPHA = clamp(a * 0.95 + trail * 0.5 * keep, 0.0, 1.0);
}
