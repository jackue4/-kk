// 半龙外形挂件（化龙果实：龙角 / 龙爪 / 肩背龙鳞，scripts/heroes/dragon_body.gd 搭的方块件）。
// 顶点数据：UV.x = 明暗（0 根部深色 … 1 亮），UV.y = 发光量（尖端 / 刃口），UV2.x = 金饰（平时金、觉醒白金）。
// 配色全走 uniform（平时苍白蓝 + 青光 + 金饰；觉醒金 + 赤 + 橙红光），set_half_aw 只改 uniform。
// 渐隐走 4×4 抖动丢像素（不进透明队列）；颜色 uniform 都是 source_color；兼容渲染器不手写 gamma。
shader_type spatial;
render_mode cull_back;

uniform vec3 col_hi : source_color = vec3(0.88, 0.96, 1.0);
uniform vec3 col_lo : source_color = vec3(0.16, 0.36, 0.72);
uniform vec3 col_glow : source_color = vec3(0.3, 0.85, 1.0);
uniform vec3 col_accent : source_color = vec3(0.98, 0.78, 0.32);
uniform float glow_k = 2.6;
uniform float fade = 1.0;
uniform float pulse = 0.0;         // 一下鼓亮（长出来 / 觉醒换色时）

varying vec3 v_d;

float bayer4(vec2 fc) {
	ivec2 q = ivec2(mod(fc, 4.0));
	int k = q.x + q.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[k] + 0.5) / 16.0;
}

void vertex() {
	v_d = vec3(UV, UV2.x);
}

void fragment() {
	if (fade < 0.999 && fade < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	float shade = v_d.x;
	float g = v_d.y;
	float acc = v_d.z;
	float gl = g * g * (1.6 - 0.6 * g);          // 只有尖端真亮，根部是深色的鳞 / 角
	vec3 base = mix(col_lo, col_hi, shade * shade * (3.0 - 2.0 * shade));
	base = mix(base, col_accent, acc);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float breathe = 0.82 + 0.18 * sin(TIME * 4.6 + shade * 3.0);
	ALBEDO = mix(base, col_glow, gl * 0.6);
	METALLIC = mix(0.25, 0.75, acc);
	ROUGHNESS = mix(0.38, 0.26, acc);
	SPECULAR = 0.65;
	RIM = 0.4;
	RIM_TINT = 0.6;
	EMISSION = col_glow * (gl * glow_k * breathe + fr * 0.25 * (0.3 + shade) + pulse * 1.5) + col_accent * acc * 0.2;
}
