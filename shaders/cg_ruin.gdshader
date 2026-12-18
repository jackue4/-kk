shader_type spatial;
// 一剑开天门 · 被劈开 / 炸翻的地（scripts/heroes/cg_ruin.gd）。2026-12-14 负责人：「觉醒大招没有场景破坏，要大面积，大破坏」。
// 一张 MultiMesh 一次画完，石块的动作全在顶点着色器里算（CPU 只在放出来的那一下写一次）：
//   INSTANCE_CUSTOM = (哪一刻出, 哪一种, 参数一, 参数二)；COLOR = (位移 x, y, z, 随机数)
//   哪一种：0 翻起来的石板（参数一 = 顶出来用多久）—— 从地里猛地顶出来、过冲一下再落稳，最后沉回地里
//           1 被掀上天的大块（参数一 = 冲上去多快，参数二 = 转多快）—— 冲到「位移」那么高、越来越慢，悬着慢慢转，最后缩没
//           2 飞出去的（参数一 = 飞多久，参数二 = 转多快）—— 抛物线：水平走「位移」的 x / z，最高到「位移」的 y
// 赛璐璐三段色，不受光（两档渲染器一个样）；走透明那一趟、写深度：画在压暗天色的那层之后，自己管自己的颜色（dusk）。
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, skip_vertex_transform, fog_disabled;

uniform float now = 0.0;
uniform float t_out = 1000000.0;      // 从哪一刻起沉回去
uniform float dusk = 0.0;             // 1 = 天被压暗的那一段：石头是暗紫的剪影，朝落点的一面被照红
uniform float heat = 0.0;             // 根上烧着的赤光（慢慢冷下来）
uniform vec3 hot_at = vec3(0.0);      // 落点
uniform vec4 c_lit : source_color = vec4(0.74, 0.7, 0.66, 1.0);
uniform vec4 c_mid : source_color = vec4(0.5, 0.46, 0.46, 1.0);
uniform vec4 c_dark : source_color = vec4(0.27, 0.24, 0.29, 1.0);
uniform vec4 n_lit : source_color = vec4(1.0, 0.3, 0.42, 1.0);
uniform vec4 n_mid : source_color = vec4(0.3, 0.03, 0.2, 1.0);
uniform vec4 n_dark : source_color = vec4(0.05, 0.01, 0.09, 1.0);
uniform vec4 c_fire : source_color = vec4(1.0, 0.2, 0.26, 1.0);
uniform vec4 c_core : source_color = vec4(1.0, 0.82, 0.8, 1.0);

varying vec3 wn;
varying vec3 wp;
varying float base_k;
varying float shade;

vec3 rot(vec3 v, vec3 ax, float a) {
	float cs = cos(a);
	float sn = sin(a);
	return v * cs + cross(ax, v) * sn + ax * dot(ax, v) * (1.0 - cs);
}

void vertex() {
	float t0 = INSTANCE_CUSTOM.x;
	float kind = INSTANCE_CUSTOM.y;
	float p1 = max(INSTANCE_CUSTOM.z, 0.001);
	float p2 = INSTANCE_CUSTOM.w;
	vec3 off = COLOR.rgb;
	float sd = COLOR.a;
	float u = now - t0;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	vec3 add = vec3(0.0);
	float gone = smoothstep(0.0, 1.0, (now - t_out - sd * 0.45) / 0.7);
	base_k = 0.0;
	if (kind < 0.5) {
		float k = clamp(u / p1, 0.0, 1.0);
		float s = k - 1.0;
		float e = 1.0 + 3.2 * s * s * s + 2.2 * s * s;
		v.y *= e * (1.0 - gone);
		v.xz *= mix(0.5, 1.0, min(e, 1.0)) * (1.0 - 0.4 * gone);
		v *= step(0.0, u);
		base_k = pow(1.0 - clamp(UV.y, 0.0, 1.0), 2.2);
	} else {
		vec3 ax = normalize(vec3(sin(sd * 91.0), cos(sd * 57.0), sin(sd * 33.0) + 0.3));
		float ang = max(u, 0.0) * p2 + sd * 6.0;
		v = rot(v - vec3(0.0, 0.45, 0.0), ax, ang);
		n = rot(n, ax, ang);
		if (kind < 1.5) {
			float k = 1.0 - exp(-max(u, 0.0) * p1);
			add = off * k + vec3(0.0, sin(now * 1.3 + sd * 40.0) * 0.6, 0.0) * k;
			v *= smoothstep(0.0, 0.12, u) * (1.0 - gone);
		} else {
			float k = clamp(u / p1, 0.0, 1.0);
			add = vec3(off.x * k, off.y * 4.0 * k * (1.0 - k), off.z * k);
			v *= step(0.0, u) * (1.0 - smoothstep(0.8, 1.0, k));
		}
	}
	vec3 w = (MODEL_MATRIX * vec4(v, 1.0)).xyz + add;
	wn = normalize(mat3(MODEL_MATRIX) * n);
	wp = w;
	shade = 0.86 + 0.28 * fract(sd * 7.31);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}

void fragment() {
	vec3 nn = normalize(wn);
	float nl = dot(nn, normalize(vec3(0.4, 0.85, 0.35)));
	vec3 day = mix(c_dark.rgb, c_mid.rgb, step(-0.05, nl));
	day = mix(day, c_lit.rgb, step(0.55, nl));
	float hl = dot(nn, normalize(hot_at + vec3(0.0, 7.0, 0.0) - wp));
	vec3 night = mix(n_dark.rgb, n_mid.rgb, step(0.05, hl));
	night = mix(night, n_lit.rgb, step(0.62, hl));
	vec3 col = mix(day * shade, night, dusk);
	// 朝落点的一面被火光照着（白天那套颜色也带一点），根上一截烧得赤亮
	col = mix(col, c_fire.rgb, clamp(heat * 0.45 * step(0.3, hl) * (1.0 - dusk), 0.0, 1.0));
	float g = clamp(heat * base_k * 1.5, 0.0, 1.0);
	col = mix(col, mix(c_fire.rgb, c_core.rgb, smoothstep(0.75, 1.0, g)), smoothstep(0.12, 0.3, g));
	ALBEDO = col;
	ALPHA = 1.0;
}
