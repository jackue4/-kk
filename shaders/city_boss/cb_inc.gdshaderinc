// 涩谷 Boss「晶渊巨像」特效公用（scripts/city_boss/cb_fx.gd；说明 _tasks/city_boss/DESIGN.md「特效第三版」）。
// 照负责人 2026-12-15 给的两张参考图：
//   热 = 画出来的光道：一条条顺着走的硬边色带，黄白 / 橙 / 珊瑚 / 绛红，中间咬进去靛蓝的尖舌，亮的一侧一道淡紫高光（激光、冲击环、刀幕都用 cb_lanes 这一套）；
//   冷 = 天裂：近黑的靛蓝里翻着品红星云，撕裂的边上爬着蓝白电丝（登场裂隙、地缝、预警里的裂星）。
// 和金门大桥「渊瞳」（蓝白、斜切碎段、色差）分开：这里是暖芯 + 暗舌 + 长流线。噪声图共用 NovaFx 的两张。

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // R 软云 G 细胞 B 丝絮 A 细颗粒
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;   // R 长条纹（顺着 U）G 火舌（顺着 V）B 裂纹 A 星点
uniform vec3 p_core : source_color = vec3(1.0, 0.975, 0.84);
uniform vec3 p_yel : source_color = vec3(1.0, 0.82, 0.22);
uniform vec3 p_org : source_color = vec3(1.0, 0.47, 0.12);
uniform vec3 p_cor : source_color = vec3(0.98, 0.25, 0.30);
uniform vec3 p_crm : source_color = vec3(0.50, 0.04, 0.22);
uniform vec3 p_ind : source_color = vec3(0.13, 0.08, 0.40);
uniform vec3 p_vio : source_color = vec3(0.45, 0.17, 0.76);
uniform vec3 p_lav : source_color = vec3(0.84, 0.74, 1.0);
uniform vec3 p_mag : source_color = vec3(0.95, 0.16, 0.62);
uniform vec3 p_ice : source_color = vec3(0.74, 0.88, 1.0);
uniform vec3 p_blu : source_color = vec3(0.22, 0.34, 1.0);

float cb_h1(float n) {
	return fract(sin(n * 12.9898 + 4.1) * 4375.5453);
}

float cb_h2(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453);
}

// 折线噪声（−0.5 ~ 0.5）：撕口的硬尖角
float cb_saw(float x) {
	float i = floor(x);
	return mix(cb_h1(i), cb_h1(i + 1.0), x - i) - 0.5;
}

// 硬边台阶（按屏幕像素抗锯齿）
float cb_st(float e, float x) {
	float w = clamp(fwidth(x) * 0.75, 0.004, 0.12);
	return smoothstep(e - w, e + w, x);
}

// 热色阶：一档一档硬切。x 0 → 1 = 绛红 → 珊瑚 → 橙 → 黄 → 黄白
vec3 cb_hot(float x) {
	vec3 c = p_crm;
	c = mix(c, p_cor, cb_st(0.22, x));
	c = mix(c, p_org, cb_st(0.42, x));
	c = mix(c, p_yel, cb_st(0.54, x));
	c = mix(c, p_core, cb_st(0.76, x));
	return c;
}

// 画一段光道。z = 顺着流向走了多远（÷ 半宽），v = 横着的位置（−1 暗的一侧 ~ 1 亮的一侧），hot 0~1 加热（炮口 / 刀头）。
// 返回：rgb 颜色、a 形状（边上被条纹咬毛）
vec4 cb_lanes(float z, float v, float tt, float sd, float hot) {
	float q = z - tt;
	float wan = texture(nz_a, vec2(q * 0.013 + sd, sd * 0.37)).r - 0.5;
	float v1 = v + wan * 0.5;
	// 三层长条纹：两头自己收尖，硬切出来就是一条条画笔道
	float s1 = texture(nz_b, vec2(q * 0.020 + sd * 1.7, v1 * 0.056 + sd)).r;
	float s2 = texture(nz_b, vec2(q * 0.024 - tt * 0.005 + sd * 3.1, v1 * 0.062 + sd * 2.3 + 0.41)).r;
	float s3 = texture(nz_b, vec2(q * 0.048 + sd * 5.3, v1 * 0.20 + 0.17)).r;
	// 热：偏亮的一侧最烫
	float hv = v1 - 0.16;
	float h = 0.66 - hv * hv * 1.15 + (s1 - 0.42) * 1.35 + (s3 - 0.45) * 0.26 + hot * 0.75;
	h = min(h, 1.0) * smoothstep(1.02, 0.80, abs(v) - hot * 0.12);
	vec3 c = cb_hot(h);
	// 靛蓝的尖舌：从暗的一侧咬进来，外面一圈紫
	float dv = v1 + 0.34;
	float d = 0.70 - dv * dv * 1.6 + (s2 - 0.46) * 1.7 + (s3 - 0.45) * 0.18 - hot * 1.1;
	c = mix(c, p_vio, cb_st(0.50, d));
	c = mix(c, p_ind, cb_st(0.60, d));
	// 亮侧的淡紫高光：一道长的，断断续续
	float lv = v - 0.70 + wan * 0.18;
	float l = 1.08 - abs(lv) / 0.22 + (s2 - 0.30) * 0.75 + (s3 - 0.5) * 0.35;
	c = mix(c, p_vio, cb_st(0.72, l));
	c = mix(c, p_lav, cb_st(0.86, l));
	c = mix(c, vec3(1.0), cb_st(1.22, l));
	// 最外面一圈深绛紫的皮
	float e = 1.0 - abs(v) + (s3 - 0.5) * 0.20;
	c = mix(mix(p_crm, p_ind, 0.35) * 0.8, c, cb_st(0.10, e));
	return vec4(c, cb_st(0.0, e));
}

// 压高光：很亮的往白里收
vec3 cb_tone(vec3 c) {
	float m = max(c.r, max(c.g, c.b));
	if (m > 1.45) {
		c = mix(c / m, vec3(1.0), clamp((m - 1.45) * 0.5, 0.0, 0.8)) * 1.45;
	}
	return c;
}
