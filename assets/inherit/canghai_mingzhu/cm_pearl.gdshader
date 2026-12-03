// 沧海明珠（2026-12-02）的珠 / 水泡：一个着色器按 mode 画两样（不读屏幕、不采贴图，手机档便宜）。
//   mode 0 明珠：实心的珍珠 —— 动漫画法的「三道硬色阶光泽」：珍珠白底 → 一道淡粉 → 一道淡青（按视角 + 一盏固定的假光，色阶之间硬边），
//          正对假光一块白高光（硬边小月牙），轮廓一圈墨线；tint 往海蓝里染（落潮时珠子转深蓝）。flash = 鼓亮一下
//   mode 1 水泡：珠中游的大水珠 / 明珠弹 —— 中间几乎透明（看得见里面的人），往轮廓走三档硬色阶的海蓝水壁 + 墨线，
//          左上一弯白高光、右下一道浅青反光，一圈顺着球面流的白速度线（流的方向随时间转）
// 颜色都是 source_color：网页兼容渲染器和桌面一样。
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform vec3 col_white : source_color = vec3(0.98, 0.96, 1.0);
uniform vec3 col_pink : source_color = vec3(1.0, 0.84, 0.9);
uniform vec3 col_cyan : source_color = vec3(0.78, 1.0, 0.97);
uniform vec3 col_sea : source_color = vec3(0.05, 0.32, 0.85);
uniform vec3 col_deep : source_color = vec3(0.01, 0.07, 0.26);
uniform vec3 col_ink : source_color = vec3(0.0, 0.03, 0.12);
uniform float tint = 0.0;        // 0 珍珠白 → 1 海蓝（落潮）
uniform float alpha = 1.0;
uniform float flash = 0.0;
uniform float wobble = 0.0;      // 水泡被打 / 撞墙时一晃（脚本给 0~1）

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
	if (mode == 1 && wobble > 0.001) {
		VERTEX *= 1.0 + wobble * 0.06 * sin(VERTEX.y * 9.0 + TIME * 30.0);
	}
}

void fragment() {
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float sil = 1.0 - nv;
	// 一盏固定在视角左上、偏侧面的假光（不随场景灯变：每个人看到的色阶一样；擦着侧面打，粉 / 青两道色阶才扫过看得见的那半边）
	vec3 L = normalize(vec3(-0.8, 0.55, 0.15));
	float lit = dot(NORMAL, L) * 0.5 + 0.5;
	if (mode == 0) {
		vec3 base = mix(col_white, col_sea, tint * 0.85);
		vec3 c = base;
		// 三道硬色阶：亮面白 → 中间一道淡粉 → 背光一道淡青 → 最暗压深
		float b1 = step(0.62, lit);
		float b2 = step(0.42, lit);
		float b3 = step(0.25, lit);
		vec3 pink = mix(col_pink, mix(col_sea, col_white, 0.45), tint);
		vec3 cyan = mix(col_cyan, col_sea, tint);
		vec3 dark = mix(mix(col_cyan, col_deep, 0.35), col_deep, tint);
		c = mix(dark, cyan, b3);
		c = mix(c, pink, b2);
		c = mix(c, base, b1);
		// 硬边高光月牙
		float hl = step(0.93, dot(NORMAL, normalize(L + VIEW)));
		c = mix(c, vec3(1.0), hl);
		// 墨线
		float ink = step(0.78, sil);
		c = mix(c, col_ink, ink);
		c = mix(c, vec3(1.0), flash * (1.0 - ink) * 0.6);
		ALBEDO = c;
		ALPHA = alpha;
	} else {
		// 水泡：中间透、往外三档海蓝水壁、最外墨线
		float w1 = step(0.45, sil);
		float w2 = step(0.66, sil);
		float w3 = step(0.86, sil);
		vec3 c = mix(col_cyan, col_white, 0.3);
		c = mix(c, mix(col_sea, col_cyan, 0.45), w1);
		c = mix(c, col_sea, w2);
		c = mix(c, col_ink, w3);
		float a = 0.1 + 0.42 * w1 + 0.3 * w2 + 0.18 * w3;
		// 左上白高光（一弯硬边）+ 右下浅青反光
		float hl = step(0.9, dot(NORMAL, normalize(vec3(-0.5, 0.7, 0.5) + VIEW * 0.6)));
		float rl = step(0.88, dot(NORMAL, normalize(vec3(0.6, -0.5, 0.4) + VIEW * 0.6))) * (1.0 - w3);
		c = mix(c, vec3(1.0), hl);
		c = mix(c, col_cyan, rl);
		a = max(a, max(hl * 0.95, rl * 0.7));
		// 顺着球面流的白速度线
		float ang = atan(lpos.z, lpos.x) + TIME * 1.6;
		float ln = step(0.94, fract(ang * 1.9 + lpos.y * 2.2)) * step(0.3, sil) * (1.0 - w3);
		c = mix(c, col_white, ln);
		a = max(a, ln * 0.85);
		c = mix(c, vec3(1.0), flash * 0.5);
		ALBEDO = c;
		ALPHA = clamp(a * alpha, 0.0, 1.0);
	}
}
