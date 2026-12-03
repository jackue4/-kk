// 飞瀑凝霜的水 —— 动漫渲染版（2026-12-02 第二版。用户：「美术效果太丑了，这个飞瀑的特效重点打磨，用动漫渲染的方式去还原这个特效」，参考图是鬼灭之刃「水之呼吸」的水）。
// 参考图里的水是这么画的，这里一条条照做：
//   · 实心的饱和蓝水体，不是半透明薄膜：alpha 只有 0 / 1（ALPHA_SCISSOR，走不透明队列，前后遮挡是对的），散的时候整块整块地剥落（硬边溶解）
//   · 硬色阶赛璐璐：深蓝 → 正蓝 → 浅青 → 白高光，四档之间没有渐变（固定一盏视角光 + 沿水流方向起伏的波纹，让色阶边界是弯的、会流动）
//   · 顺着水流的一道道白色细平行线（速度线），疏密不一、断断续续往前流；偶尔一道深蓝的笔触
//   · 边缘是锯齿状的白色泡沫（带子两边 / 外壳轮廓），最外一刀切开，不留发光雾边
//   · foam 1 = 白浪花材质（水花冠、溅起的浪尖）：白色为主、根部一档浅青、顶端锯齿
// UV.x = 沿水流的长度（米，flow 正 = 沿 +UV.x 流），UV.y 0 → 1 横跨（外壳 = 绕一圈）；UV2.x 沿整条 0 → 1（两头锯齿状切掉）。
// 颜色都是 source_color（网页兼容渲染器一样）；不读屏幕、不采贴图噪声（手机档也能铺大面）。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_hi : source_color = vec3(0.95, 0.99, 1.0);      // 白（高光 / 泡沫 / 速度线）
uniform vec3 col_light : source_color = vec3(0.45, 0.82, 1.0);   // 浅青
uniform vec3 col_mid : source_color = vec3(0.08, 0.45, 0.95);    // 正蓝（水身）
uniform vec3 col_lo : source_color = vec3(0.02, 0.14, 0.45);     // 深蓝（背光）
uniform vec3 col_ink : source_color = vec3(0.01, 0.07, 0.30);    // 笔触 / 最暗
uniform float alpha = 1.0;
uniform float flow = 6.0;
uniform float shell = 0.0;        // 0 带子 · 1 外壳（圆筒 / 浪身）
uniform float foam = 0.0;         // 1 = 白浪花材质
uniform float age = 0.0;          // 0 → 1 整块剥落
uniform float flash = 0.0;
uniform float seed = 0.0;
uniform float body_a = 0.97;      // （留着兼容老参数；alpha 现在是硬切）
uniform float lines = 7.0;        // 横跨方向有几道速度线
uniform float jag = 1.0;          // 边缘锯齿多碎
uniform vec2 near_fade = vec2(1.0, 2.6);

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
	// ---- 色阶：侧上方一盏视角光（迎光的一侧浅青 / 白、背光一侧深蓝，正对镜头的大面是正蓝）+ 带子横跨的「圆柱」明暗 + 沿水流起伏的弯边界 ----
	vec3 L = normalize(vec3(-0.7, 0.6, 0.2));
	float ndl = 0.5 + 0.5 * dot(NORMAL, L);
	float e = abs(v - 0.5) * 2.0;
	float round_v = sqrt(max(1.0 - e * e, 0.0));
	float shade = shell > 0.5 ? ndl : 0.22 + 0.5 * round_v + 0.12 * (ndl - 0.5);
	shade += 0.07 * sin(u * 1.3 - tm * 0.22 + v * 6.0 + seed) + 0.05 * sin(u * 3.7 + tm * 0.11 + seed * 2.0);
	vec3 col = shade < 0.34 ? col_lo : (shade < 0.68 ? col_mid : (shade < 0.88 ? col_light : col_hi));
	// ---- 速度线：横跨方向 lines 道，每道断断续续往前流（硬边）----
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
		col = mix(col, col_ink, speed_line);         // 少数几道是深色笔触
	} else {
		col = mix(col, col_hi, speed_line * step(0.25, shade));
	}
	// ---- 边缘泡沫：带子两边 / 外壳轮廓，锯齿状的白边 + 最外一刀切开 ----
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
	// ---- 两头：锯齿状切掉（不是淡出）----
	float jt = 0.04 * sin(v * 17.0 + seed * 3.0) + 0.03 * sin(v * 41.0 - seed);
	a *= step(0.03 + jt, t) * step(t, 0.97 - jt);
	// ---- 剥落：一块一块地掉（硬边）----
	float chunk = h2(floor(vec2(u * 1.6, v * 5.0))) * 0.65 + 0.35 * (0.5 + 0.5 * sin(u * 4.1 + v * 11.0 + seed));
	a *= step(age * 1.02, chunk);
	col = mix(col, col_hi, flash * 0.6);
	// ---- 贴着镜头的切掉（大件从镜头前擦过不糊屏）----
	float nd = length(VERTEX);
	a *= step(mix(near_fade.x, near_fade.y, h2(floor(vec2(u * 2.0, v * 6.0)))), nd);
	ALBEDO = col;
	ALPHA = a * step(0.01, alpha);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
