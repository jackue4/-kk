// NovaFx 公用（scripts/nova_fx/nv.gd；说明 _tasks/nova_fx/README.md）。
// 画法：多层噪声流动 + 侵蚀溶解 + 五色温度渐变（暗 → 深 → 本色 → 亮 → 白芯）+ 自己画的光晕；预乘混合一遍画完
// （屏幕 = 颜色 + (1 − 遮挡) × 背景：火的实心部分真的挡住后面，光晕是加上去的，叠在亮地面上也不发灰）。
// 亮度压在 1 附近：网页档没有泛光，光晕都是自己画的；桌面档过 1 的那一点交给关卡的泛光添彩。

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;   // 形：R 软云 G 细胞 B 丝絮 A 细颗粒
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;   // 流：R 长条纹 G 火舌 B 裂纹 A 星点
uniform vec4 c_core : source_color = vec4(1.0, 0.98, 0.88, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.84, 0.34, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.46, 0.07, 1.0);
uniform vec4 c_deep : source_color = vec4(0.80, 0.09, 0.05, 1.0);
uniform vec4 c_dark : source_color = vec4(0.16, 0.015, 0.07, 1.0);
uniform float band = 0.6;      // 色阶：0 = 平滑渐变，1 = 一档一档硬切（档线是抗锯齿的）
uniform float gain = 1.0;

// 五色温度渐变：x 0 → 1 = 暗 → 深 → 本色 → 亮 → 白芯
vec3 nv_ramp(float x) {
	x = clamp(x, 0.0, 1.0);
	float q = x * 4.0;
	float i = floor(q);
	float f = q - i;
	float w = mix(0.5, 0.06, band);
	f = smoothstep(0.5 - w, 0.5 + w, f);
	float y = i + f;
	vec3 c = mix(c_dark.rgb, c_deep.rgb, clamp(y, 0.0, 1.0));
	c = mix(c, c_body.rgb, clamp(y - 1.0, 0.0, 1.0));
	c = mix(c, c_hot.rgb, clamp(y - 2.0, 0.0, 1.0));
	c = mix(c, c_core.rgb, clamp(y - 3.0, 0.0, 1.0));
	return c;
}

float nv_sq(float v) {
	return v * v;
}

vec2 nv_rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

float nv_hash(float n) {
	return fract(sin(n * 127.1 + 3.7) * 43758.5453);
}

float nv_hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 高光软压：很亮的地方往白芯色收，不让单个通道先顶死变成纯黄 / 纯红
vec3 nv_tone(vec3 c) {
	float m = max(c.r, max(c.g, c.b));
	if (m > 1.0) {
		c = mix(c / m, vec3(1.0), clamp((m - 1.0) * 0.6, 0.0, 1.0)) * min(m, 1.6);
	}
	return c;
}
