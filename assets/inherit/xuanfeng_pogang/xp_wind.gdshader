// 旋风破罡的风 —— 动漫渲染（2026-12-02 第二版。用户：「游戏特效尽量统一风格，用动漫渲染风去做」；同批飞瀑的水已经按鬼灭「水之呼吸」改成赛璐璐）。
// 规矩（.claude/skills/inherit-forge/SKILL.md「特效统一风格」）：每样东西 2~3 个硬边色阶 + 墨线勾边，造型是速度线 / 断续的风弧，不要柔光、不要灰扑扑的半透明。
// alpha 只有 0 / 1（ALPHA_SCISSOR，走不透明队列，前后遮挡是对的）；散的时候一块块剥落；贴着镜头的部分按块切掉。
// 两种用法（shell）：
//   0 风带：UV.x = 沿带子的长度（米），UV.y 0 → 1 横跨。薄荷青身、往两边一档深青、最外一刀墨线，身上一道道白色速度线顺着 UV.x 流
//   1 龙卷外壳：只画轮廓那一圈（深青 + 外缘白 + 最外墨线，锯齿状）和壳上螺旋的白色速度线，壳的正面是空的 —— 看得见里面的风带，又不是一层雾
// UV2.x = 沿整条带子 / 沿高度 0 → 1（两头锯齿状切掉）。颜色 uniform 都是 source_color；不读屏幕、不采噪声。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_hi : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 col_mid : source_color = vec3(0.55, 0.95, 0.85);
uniform vec3 col_lo : source_color = vec3(0.03, 0.2, 0.2);
uniform vec3 col_ink : source_color = vec3(0.01, 0.06, 0.07);
uniform float alpha = 1.0;
uniform float flow = 6.0;
uniform float shell = 0.0;
uniform float age = 0.0;
uniform float flash = 0.0;
uniform float seed = 0.0;
uniform float body_a = 0.78;      // （留着兼容老参数：现在 alpha 是硬切）
uniform vec2 near_fade = vec2(1.2, 3.2);

float h1(float n) {
	return fract(sin(n * 91.7 + seed * 13.1) * 43758.5453);
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 2.7) * 43758.5453);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = UV2.x;
	float tm = TIME * flow;
	// 速度线：横跨方向几道，每道断断续续往前流（硬边）
	float nl = shell < 0.5 ? 3.0 : 7.0;
	float lv = v * nl + 0.3 * sin(u * 0.5 + seed);
	float lane = floor(lv);
	float fv = fract(lv);
	float hl = h1(lane);
	float wl = 0.1 + 0.08 * h1(lane + 5.0);
	float on_lane = step(0.5 - wl, fv) * step(fv, 0.5 + wl);
	float run = fract(u * (0.12 + 0.1 * hl) - tm * (0.12 + 0.06 * hl) + hl * 7.0);
	float dash = on_lane * step(run, 0.3 + 0.3 * h1(lane + 3.0));
	// 锯齿：风的边是撕开的
	float j = 0.07 * sin(u * 3.3 + seed * 4.0 - tm * 0.3) + 0.05 * sin(u * 8.7 - tm * 0.5) + 0.04 * (h2(vec2(floor(u * 5.0), lane)) - 0.5);
	vec3 col;
	float a;
	if (shell < 0.5) {
		float e = abs(v - 0.5) * 2.0 + j;
		col = col_mid;
		col = mix(col, col_lo, step(0.5, e));
		col = mix(col, col_hi, dash * step(e, 0.5));
		col = mix(col, col_ink, step(0.82, e));
		a = step(e, 0.97);
	} else {
		float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		float sil = 1.0 - nv + j * 0.8;
		float band = step(0.6, sil);
		col = col_lo;
		col = mix(col, col_mid, step(0.7, sil));
		col = mix(col, col_hi, step(0.82, sil));
		col = mix(col, col_ink, step(0.92, sil));
		// 壳的正面：只留螺旋的白色速度线
		col = mix(col, col_hi, dash * (1.0 - band));
		a = max(band, dash);
	}
	// 两头锯齿状切掉
	float jt = 0.05 * sin(v * 13.0 + seed * 3.0) + 0.03 * sin(v * 37.0 - seed);
	a *= step(0.03 + jt, t) * step(t, 0.97 - jt);
	// 剥落：一块一块
	float chunk = h2(floor(vec2(u * 1.8, v * 4.0))) * 0.65 + 0.35 * (0.5 + 0.5 * sin(u * 4.1 + v * 9.0 + seed));
	a *= step(age * 1.02, chunk);
	col = mix(col, col_hi, flash * 0.6);
	// 贴着镜头的按块切掉
	a *= step(mix(near_fade.x, near_fade.y, h2(floor(vec2(u * 2.0, v * 5.0)))), length(VERTEX));
	ALBEDO = col;
	ALPHA = a * step(0.01, alpha);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
