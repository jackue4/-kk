// 剑武器的刀身「流光」（2026-12-04，用户：「剑的模型改为 Dao08_ShiKongLieXiDao……我不需要原来剑的贴图，你改为流光的效果」「根据玩家当前的等级，分几个不同的光效品质」）。
// 不用原贴图：暗色刀身 + 顺着刀身往刀尖流的光带（硬边两级色阶，动漫风）+ 勾边的轮廓光 + 高品质的星点 / 七彩。
// 各品质的颜色和参数由 scripts/blade_flow.gd 的 TIERS 填进来；颜色一律按屏幕色（sRGB）给，桌面档在这里换成线性，网页的兼容渲染器不换（它自己把 ALBEDO / EMISSION 当 sRGB）。
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform vec4 base_col = vec4(0.2, 0.22, 0.26, 1.0);
uniform vec4 flow_col = vec4(0.6, 0.9, 1.0, 1.0);
uniform vec4 core_col = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 rim_col = vec4(0.5, 0.85, 1.0, 1.0);
uniform float bands = 1.0;        // 刀身上同时有几道光
uniform float speed = 0.4;        // 每秒流过几个刀身长
uniform float band_w = 0.16;      // 一道光（连拖尾）占多长
uniform float energy = 1.5;
uniform float rim_k = 0.0;
uniform float glow_k = 0.15;      // 整把刀常亮的底光
uniform float sparkle_k = 0.0;
uniform float rainbow_k = 0.0;
uniform float layer2_k = 0.0;     // 反向流的第二层细光
uniform float boost = 1.0;        // 觉醒 / 蓄力时脚本拉高
uniform float z_grip = 4.0;       // 模型本地坐标（Z 轴是刀长方向）
uniform float z_tip = -106.0;
uniform float x_min = -22.0;
uniform float x_max = 16.0;
uniform bool orb = false;         // 护手上的太极圆盘：整块按品质色呼吸

varying float v_along;
varying float v_side;

vec3 lin(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash2(ivec2 p) {
	return float(hash_u(uint(p.x) * 1973u + uint(p.y) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

vec3 hue(float h) {
	vec3 k = clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return mix(vec3(1.0), k, 0.75);
}

void vertex() {
	v_along = (VERTEX.z - z_grip) / (z_tip - z_grip);
	v_side = (VERTEX.x - x_min) / (x_max - x_min);
}

void fragment() {
	vec3 base = lin(base_col.rgb);
	ALBEDO = base;
	METALLIC = 0.7;
	ROUGHNESS = 0.28;
	float t = TIME;
	float fr = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 fc = flow_col.rgb;
	if (orb) {
		// 太极圆盘：品质色慢慢呼吸
		float br = 0.75 + 0.25 * sin(t * 2.4);
		vec3 oc = mix(fc, hue(t * 0.12), rainbow_k);
		EMISSION = lin(oc) * energy * 0.55 * br * boost;
	} else {
		// 刀身那一段（护手以上）才流光
		float blade = smoothstep(0.1, 0.2, v_along);
		float a = clamp(v_along, 0.0, 1.0);
		// 一道窄光从柄往刀尖滑：硬边两级（亮芯 + 一截拖尾），贴着轮廓最亮 —— 像光顺着刃口流过去
		float f = fract(a * bands - t * speed);
		float d = 1.0 - f;                       // 0 = 光头
		float w = band_w;
		float core = step(d, w * 0.25);
		float tail = step(d, w) * (1.0 - core) * (floor((1.0 - d / w) * 3.0 + 1.0) / 3.0);   // 拖尾三级色阶
		float f2 = fract(a * (bands + 1.0) + t * speed * 0.55 + 0.37);
		float l2 = step(1.0 - f2, w * 0.12) * layer2_k;
		if (rainbow_k > 0.0) {
			fc = mix(fc, hue(a * 0.9 - t * 0.2), rainbow_k);
		}
		float edge = 0.25 + 0.75 * step(0.45, fr);
		vec3 em = (lin(fc) * (tail * 0.7 + l2 * 0.6) + lin(core_col.rgb) * core) * edge;
		// 常亮底光：贴着轮廓的一圈细光（硬切一档），越往刀尖越亮
		float rim = step(0.7, fr) * rim_k;
		em += lin(rim_col.rgb) * rim * (0.35 + 0.65 * a);
		em += lin(rim_col.rgb) * glow_k * (0.3 + 0.7 * a);
		em *= blade;
		// 星点：刀身上零星一闪（高品质）
		if (sparkle_k > 0.0) {
			ivec2 cell = ivec2(int(floor(a * 60.0)), int(floor(v_side * 9.0)));
			float h = hash2(cell);
			float ph = fract(h * 7.3 + t * (0.4 + h));
			float on = step(0.94, h) * step(ph, 0.15);
			em += lin(core_col.rgb) * on * sparkle_k * blade * 1.5;
		}
		EMISSION = em * energy * boost;
	}
}
