// 赛璐璐「实体件」：角色身上的常驻外形（角 / 爪 / 臂铠 / 法相 / 冰块 / 岩块 / 召唤物）。
//   · 三档硬色阶：col_hi / col_mid / col_lo（固定一盏视角空间左上光：屏幕上永远左上亮、右下暗，同动画）
//   · 发光只在尖端 / 箍 / 刃口：网格 UV2.x 写 0（根部深色）→ 1（尖端发光），没有 UV2 = 不发光
//   · 暗面一侧一道 col_rim 边光；外轮廓墨线二选一：line_w > 0 在本通道按 N·V 画，或 next_pass 挂 toon_outline（方块件 / 硬边件用后者）
//   · 渐隐走 4×4 抖动丢像素（fade 1→0），不进透明队列；pulse 鼓亮一下（≤0.3 秒自己退掉，常驻发光靠 UV2 别靠 pulse）
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec3 col_hi : source_color = vec3(0.88, 0.96, 1.0);
uniform vec3 col_mid : source_color = vec3(0.35, 0.58, 0.9);
uniform vec3 col_lo : source_color = vec3(0.1, 0.2, 0.48);
uniform vec3 col_glow : source_color = vec3(0.4, 0.95, 1.0);
uniform vec3 col_rim : source_color = vec3(1.0, 0.8, 0.4);
uniform vec3 col_ink : source_color = vec3(0.03, 0.05, 0.12);
uniform float band_hi = 0.45;
uniform float band_lo = -0.1;
uniform float line_w = 0.0;
uniform float rim_k = 1.0;
uniform float fade = 1.0;
uniform float pulse = 0.0;

float bayer4(vec2 fc) {
	ivec2 q = ivec2(mod(fc, 4.0));
	int k = q.x + q.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[k] + 0.5) / 16.0;
}

void fragment() {
	if (fade < 0.999 && fade < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 L = normalize(vec3(-0.45, 0.75, 0.5));   // 视角空间
	float ndl = dot(NORMAL, L);
	vec3 c = ndl > band_hi ? col_hi : (ndl > band_lo ? col_mid : col_lo);
	float g = clamp(UV2.x, 0.0, 1.0);
	c = mix(c, col_glow, step(0.5, g));            // 发光区也是硬边
	float nv = abs(dot(NORMAL, VIEW));
	float lit_side = dot(normalize(NORMAL.xy + vec2(1e-4)), normalize(L.xy));
	c = mix(c, col_rim, step(nv, 0.28) * step(0.2, lit_side) * rim_k);
	c = mix(c, col_hi, clamp(pulse, 0.0, 1.0) * 0.7);
	c = mix(c, col_ink, step(nv, line_w));
	ALBEDO = c;
}
