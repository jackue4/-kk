// 赛璐璐「流体带」：水流 / 水龙 / 绸带 / 气流 / 火舌带 都用它（照鬼灭「水之呼吸」那种动漫水的画法）。
//   · 实心、不半透明：alpha 只有 0 / 1（ALPHA_SCISSOR，走不透明队列，前后遮挡正确）；消散 = 一块块硬边剥落（age 0→1），不是淡出
//   · 四档硬色阶：col_lo 背光 → col_mid 本体 → col_light 迎光 → col_hi 高光，档与档之间没有渐变；起伏的波纹让色阶边界弯曲、流动
//   · 顺着流向的白色细平行线（速度线），断断续续往前跑；少数几道是深色笔触
//   · 边缘：锯齿状白泡沫 + 最外一刀切掉，不留发光雾边
//   · foam = 1：白浪花材质（水花冠、浪尖）
// 网格约定：UV.x = 沿流向的长度（米），UV.y 0→1 横跨（shell = 1 时绕一圈）；UV2.x = 沿整条 0（根）→1（头），两头锯齿切掉。
// 颜色全是 source_color：桌面 Forward+ 和 手机 / 网页 Compatibility 看到的一样。不读屏幕、不采贴图，手机上也能铺大面。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_hi : source_color = vec3(0.95, 0.99, 1.0);      // 白（高光 / 泡沫 / 速度线）
uniform vec3 col_light : source_color = vec3(0.45, 0.82, 1.0);   // 迎光
uniform vec3 col_mid : source_color = vec3(0.08, 0.45, 0.95);    // 本体
uniform vec3 col_lo : source_color = vec3(0.02, 0.14, 0.45);     // 背光
uniform vec3 col_ink : source_color = vec3(0.01, 0.07, 0.30);    // 笔触 / 最暗
uniform float alpha = 1.0;        // 0 = 整个不画
uniform float flow = 6.0;         // 速度线 / 波纹流多快
uniform float shell = 0.0;        // 0 带子 · 1 外壳（圆筒 / 浪身，按 N·V 画轮廓泡沫）
uniform float foam = 0.0;         // 1 = 白浪花材质
uniform float age = 0.0;          // 0 → 1 整块剥落
uniform float flash = 0.0;        // 0~1 整体提白一下（命中 / 出现那一帧）
uniform float seed = 0.0;
uniform float lines = 7.0;        // 横跨方向几道速度线
uniform float jag = 1.0;          // 边缘锯齿多碎
uniform vec2 near_cut = vec2(1.0, 2.6);   // 离镜头这么近（米）的部分按块切掉，大件擦过镜头不糊屏

float h1(float n) {
	return fract(sin(n * 78.233 + seed * 11.7) * 43758.5453);
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 3.1) * 43758.5453);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float t = UV2.x;
	float tm = TIME * flow;
	float a = 1.0;
	// ---- 色阶：固定一盏左上的「视角光」+ 带子横跨的圆柱明暗 + 沿流向起伏的弯边界 ----
	vec3 L = normalize(vec3(-0.7, 0.6, 0.2));
	float ndl = 0.5 + 0.5 * dot(NORMAL, L);
	float e = abs(v - 0.5) * 2.0;
	float round_v = sqrt(max(1.0 - e * e, 0.0));
	float shade = shell > 0.5 ? ndl : 0.22 + 0.5 * round_v + 0.12 * (ndl - 0.5);
	shade += 0.07 * sin(u * 1.3 - tm * 0.22 + v * 6.0 + seed) + 0.05 * sin(u * 3.7 + tm * 0.11 + seed * 2.0);
	vec3 col = shade < 0.34 ? col_lo : (shade < 0.68 ? col_mid : (shade < 0.88 ? col_light : col_hi));
	// ---- 速度线：横跨 lines 道，每道断续往前流（硬边）----
	float lv = v * lines + 0.35 * sin(u * 0.45 + seed);
	float lane = floor(lv);
	float fv = fract(lv);
	float hl = h1(lane);
	float wline = 0.09 + 0.1 * h1(lane + 7.0);
	float on_lane = step(0.5 - wline, fv) * step(fv, 0.5 + wline);
	float run = fract(u * (0.05 + 0.06 * hl) - tm * (0.05 + 0.03 * hl) + hl * 9.0);
	float dash = step(run, 0.35 + 0.4 * h1(lane + 3.0));
	float speed_line = on_lane * dash;
	if (hl > 0.82) {
		col = mix(col, col_ink, speed_line);
	} else {
		col = mix(col, col_hi, speed_line * step(0.25, shade));
	}
	// ---- 边缘泡沫：锯齿白边 + 最外一刀切开 ----
	float j = jag * (0.06 * sin(u * 3.1 + seed * 5.0 - tm * 0.3) + 0.05 * sin(u * 8.3 + seed - tm * 0.6) + 0.04 * (h2(vec2(floor(u * 6.0), seed)) - 0.5));
	if (shell < 0.5) {
		float fe = e + j;
		col = mix(col, col_hi, step(0.74, fe));
		col = mix(col, col_light, step(0.74, fe) * step(fe, 0.79));
		a *= step(fe, 0.97);
	} else {
		float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		float sil = 1.0 - nv + j * 0.6;
		col = mix(col, col_hi, step(0.86, sil));
	}
	// ---- 白浪花材质 ----
	if (foam > 0.5) {
		float fs = shade + 0.25 * (1.0 - t);
		col = fs < 0.55 ? col_light : col_hi;
		col = mix(col, col_mid, step(t, 0.12) * 0.6);
	}
	// ---- 两头锯齿切掉（不是淡出）----
	float jt = 0.04 * sin(v * 17.0 + seed * 3.0) + 0.03 * sin(v * 41.0 - seed);
	a *= step(0.03 + jt, t) * step(t, 0.97 - jt);
	// ---- 剥落：一块一块地掉 ----
	float chunk = h2(floor(vec2(u * 1.6, v * 5.0))) * 0.65 + 0.35 * (0.5 + 0.5 * sin(u * 4.1 + v * 11.0 + seed));
	a *= step(age * 1.02, chunk);
	col = mix(col, col_hi, flash * 0.6);
	// ---- 贴着镜头的切掉 ----
	a *= step(mix(near_cut.x, near_cut.y, h2(floor(vec2(u * 2.0, v * 6.0)))), length(VERTEX));
	ALBEDO = col;
	ALPHA = a * step(0.01, alpha);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
