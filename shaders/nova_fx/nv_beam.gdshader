// NovaFx 光炮 / 光柱（开口圆筒，半径 1、高 0~1，UV.y 沿炮身）。两层各用一个材质：
// mode 0 = 芯：正对镜头的中线白热，往两边 亮 → 本色 → 深，轮廓被沿炮身高速流动的条纹咬成毛边；一节节亮斑顺着炮身冲过去；
// mode 1 = 外鞘（比芯粗一圈）：稀疏的流丝 + 螺旋缠着的能量丝，大部分镂空，看得见里面的芯；
// 两头按噪声收掉（cap0 / cap1 = 起点 / 终点各收多长，占炮身的比例）。k：0 → 1 = 细线 → 全粗（收的时候倒着走）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float k = 1.0;
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float mode = 0.0;
uniform float vrep = 4.0;       // 条纹沿炮身重复几次（脚本按 长 ÷ 粗 给）
uniform float flow = 1.0;       // 流动方向 / 速度（正 = 从 UV.y 0 流向 1）
uniform float cap0 = 0.0;
uniform float cap1 = 0.0;
uniform float heat = 1.0;
uniform float taper = 1.0;      // 起点的粗细 ÷ 终点的粗细（< 1 = 喇叭口：喷流从嘴里出来越喷越粗）

void vertex() {
	VERTEX.xz *= mix(taper, 1.0, UV.y);
}

void fragment() {
	float f = abs(dot(normalize(NORMAL), VIEW));
	float v = UV.y;
	float ends = 1.0;
	if (cap0 > 0.0) {
		ends *= smoothstep(0.0, cap0, v);
	}
	if (cap1 > 0.0) {
		ends *= smoothstep(0.0, cap1, 1.0 - v);
	}
	vec3 col;
	float a;
	if (mode < 0.5) {
		if (!FRONT_FACING) {
			discard;
		}
		float s1 = texture(nz_b, vec2(v * vrep * 0.35 - t * 2.4 * flow + seed, UV.x * 2.0)).r;
		float s2 = texture(nz_b, vec2(v * vrep * 0.17 - t * 1.5 * flow + seed * 2.0, UV.x * 3.0 + 0.31)).r;
		float n = s1 * 0.6 + s2 * 0.5;
		float pulse = pow(0.5 + 0.5 * sin(v * vrep * 1.3 - t * 16.0 * flow + seed), 5.0);
		float shape = f * 1.2 + (n - 0.5) * 0.42 + pulse * 0.08;
		float th = mix(1.12, 0.26, k) + (1.0 - ends) * 0.9;
		float body = smoothstep(th, th + 0.05, shape);
		float x = 0.36 + (shape - th) * 0.6 + (n - 0.4) * 0.3 + pulse * 0.14 + (heat - 1.0) * 0.3;
		col = nv_ramp(x);
		float rim = smoothstep(th, th + 0.03, shape) * (1.0 - smoothstep(th + 0.03, th + 0.12, shape));
		col += c_hot.rgb * rim * 0.4;
		a = body * 0.97;
		col *= a;
	} else {
		float s1 = texture(nz_b, vec2(v * vrep * 0.5 - t * 3.4 * flow + seed, UV.x * 5.0)).r;
		float spiral = UV.x * 2.0 + v * vrep * 0.22;
		float s2 = texture(nz_a, vec2(spiral + seed, v * vrep * 0.3 - t * 1.6 * flow)).b;
		float n = s1 * 0.75 + s2 * 0.7;
		float th = mix(1.25, 0.52, k) + (1.0 - ends) * 0.8;
		float body = smoothstep(th, th + 0.2, n * (0.5 + 0.6 * f));
		float x = 0.36 + n * 0.42 + s2 * 0.2;
		col = nv_ramp(x) * body * 0.85;
		a = body * 0.38;
		// 轮廓上一圈很淡的光（把炮的粗细交代清楚）
		col += c_body.rgb * pow(1.0 - f, 3.0) * 0.16 * k * ends;
	}
	col *= gain;
	ALBEDO = nv_tone(col);
	ALPHA = clamp(a, 0.0, 1.0);
}
