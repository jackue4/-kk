// 近处网点化（傀儡 / 长爪 / 真身 / 法相和墨线共用）：挡在镜头跟前、或者挡在镜头和主角之间的那一块，化成漫画网点透开 —— 再大的手也不会糊住人。
uniform float near_on = 0.0;                      // 平时开打 1，演出 0（特写要看清楚）
uniform float near_d = 0.0;                       // 镜头到主角多远（米）
uniform vec2 near_p = vec2(0.5, 0.6);             // 主角在屏幕哪儿（UV）

bool pg_near(vec2 fc, vec3 vtx, vec2 suv, vec2 vp) {
	float d = length(vtx);
	if (near_on < 0.01 || d > near_d - 1.0) {
		return false;
	}
	float a = 1.0 - smoothstep(near_d * 0.30, near_d * 0.80, d);
	float r = length((suv - near_p) * vec2(vp.x / vp.y, 1.0));
	a = max(a, 1.0 - smoothstep(0.15, 0.32, r)) * near_on;
	float cell = max(vp.y / 130.0, 4.0);
	vec2 q = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * fc / cell;
	float dot_r = length(fract(q) - 0.5);         // 0 点心 → 0.707 格角
	return dot_r > mix(0.74, 0.17, a);
}
