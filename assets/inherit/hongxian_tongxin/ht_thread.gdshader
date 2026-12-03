// 红线同心（2026-12-02，凡阶 · 护）的画面：一张着色器按 mode 画几样（网页首放只编一次）。全是面片 / 线带上画出来的虚影（用户 12-02「都用虚影」）。
// 第二版（用户 12-02「统一动漫渲染风」）：每样都是 3~4 档硬边色 + 墨边，不用柔和渐变。
// mode 0 红线（ImmediateMesh 的线带，UV.x 沿线 0 我 → 1 他、UV.y 0~1 横跨）：墨边 / 暗红 / 胭脂 / 白芯硬边四档，一节节速度线从我这头流到他那头；
//        taut = 绷直发亮（收线 / 拔河），pulse = 一颗心形光的位置（0~1，< 0 不画；回响 / 同伤那一下从我冲到他）。
// mode 1 心形（朝镜头的面片）：胭脂心 + 墨边 + 亮芯（心结炸开的碎片、命中那一下、生死契的心跳）。
// mode 2 金铃光（朝镜头）：金色圆 + 墨边，一点高光（线头的铃 / 手腕的铃）。
// mode 3 同心结（朝镜头）：一个菱形的盘长结（四个圈 + 中间一格）+ 底下两缕金穗。
// 颜色都是 source_color：网页兼容渲染器一样。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 col_lo : source_color = vec3(0.30, 0.02, 0.08);
uniform vec3 col_mid : source_color = vec3(0.92, 0.12, 0.28);
uniform vec3 col_hi : source_color = vec3(1.0, 0.70, 0.75);
uniform vec3 col_gold : source_color = vec3(1.0, 0.82, 0.45);
uniform vec3 col_ink : source_color = vec3(0.10, 0.0, 0.03);
uniform int mode = 0;
uniform float alpha = 1.0;
uniform float taut = 0.0;
uniform float pulse = -1.0;
uniform float flow = 1.0;
uniform bool bb = false;          // 朝镜头（心 / 铃 / 结这些面片）

void vertex() {
	if (bb) {
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sc.x, INV_VIEW_MATRIX[1] * sc.y, INV_VIEW_MATRIX[2] * sc.z, MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

float heart(vec2 p) {
	// p ∈ [-1, 1]：心形的距离近似（< 0 在里面）
	p.y = -p.y * 1.1 + 0.25;
	p.x = abs(p.x);
	float a = atan(p.x, p.y) / 3.14159;
	float r = length(p);
	float h = abs(a);
	float d = (13.0 * h - 22.0 * h * h + 10.0 * h * h * h) / (6.0 - 5.0 * h);
	return r - d * 0.62;
}

void fragment() {
	vec2 uv = UV;
	if (mode == 0) {
		// 第二版（统一动漫渲染风）：硬边四档 —— 白芯 / 胭脂 / 暗红 / 墨边；流光是一节节硬边的速度线（我 → 他）
		float x = abs(uv.y - 0.5) * 2.0;
		vec3 c = x < 0.22 ? col_hi : (x < 0.58 ? col_mid : (x < 0.8 ? col_lo : col_ink));
		float f = fract(uv.x * 3.0 - TIME * 1.6 * flow);
		float dash = step(0.8, f) * step(x, 0.58);
		c = mix(c, col_hi, dash * (0.75 + 0.25 * taut));
		c = (taut > 0.5 && x < 0.4) ? col_hi : c;
		if (pulse >= 0.0) {
			c = abs(uv.x - pulse) < 0.05 && x < 0.8 ? col_hi : c;
		}
		ALBEDO = c;
		ALPHA = alpha;
	} else if (mode == 1) {
		vec2 p = uv * 2.0 - 1.0;
		float d = heart(p);
		if (d > 0.04) {
			discard;
		}
		vec3 c = d < -0.32 ? col_hi : (d < -0.04 ? col_mid : col_ink);
		ALBEDO = c;
		ALPHA = alpha;
	} else if (mode == 2) {
		vec2 p = uv * 2.0 - 1.0;
		float r = length(p);
		if (r > 1.0) {
			discard;
		}
		// 金铃：受光一半亮金 / 背光一半暗金 / 一点白高光 / 墨圈（硬边）
		vec3 c = (p.x + p.y) < -0.1 ? col_gold * 1.15 : col_gold * 0.68;
		c = length(p - vec2(-0.32, -0.34)) < 0.2 ? vec3(1.0) : c;
		c = r > 0.8 ? col_ink : c;
		ALBEDO = c;
		ALPHA = alpha;
	} else {
		vec2 p = uv * 2.0 - 1.0;
		// 菱形盘长结：转 45° 的方框，里面一圈格线，四角四个小圈
		vec2 q = vec2(p.x + p.y, p.y - p.x) * 0.7071;
		float box = max(abs(q.x), abs(q.y));
		float body = 1.0 - smoothstep(0.52, 0.56, box);
		float grid = (1.0 - smoothstep(0.03, 0.07, abs(fract(q.x * 3.0 + 0.5) - 0.5))) + (1.0 - smoothstep(0.03, 0.07, abs(fract(q.y * 3.0 + 0.5) - 0.5)));
		float loops = 0.0;
		for (int i = 0; i < 4; i++) {
			float a = float(i) * 1.5708;
			vec2 lc = vec2(cos(a), sin(a)) * 0.62;
			loops = max(loops, 1.0 - smoothstep(0.02, 0.06, abs(length(p - lc) - 0.16)));
		}
		float tassel = (1.0 - smoothstep(0.03, 0.07, abs(abs(p.x) - 0.08))) * step(0.55, p.y) * step(p.y, 0.98);
		if (body < 0.01 && loops < 0.01 && tassel < 0.01) {
			discard;
		}
		vec3 c = mix(col_mid, col_lo, clamp(grid, 0.0, 1.0) * 0.7);
		c = mix(c, col_ink, smoothstep(0.48, 0.55, box) * body);
		c = mix(c, col_mid, loops);
		c = mix(c, col_gold, tassel);
		ALBEDO = c;
		ALPHA = alpha * max(max(body, loops), tassel);
	}
}
