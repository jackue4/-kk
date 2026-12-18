// VH-01 载具：喷口的氮气火焰（沿 −z 喷的一截锥筒，scripts/vehicle/vh_fx.gd）。2026-12-17 VS-01 负责人「氮气特效更细腻」重做：
// 每个喷口两层 —— layer 0 外焰：被噪声撕开的焰边 + 顺着喷流的细丝 + 五段色温（尾巴冷、芯里热），尾梢碎成一缕缕散掉；
//                 layer 1 焰芯：细长的亮芯 + 一节一节钉在喷口后面不动的马赫菱（真喷流的激波结就是不跟着火走的）。
// power 0 → 1 = 长出来；gold = 1 换成黄氮那套金色；tier = 黄氮档（0~3，越高菱越多、越长越亮）；
// sig / sig_k = 高品质车的签名边色（外焰最外一圈染一层），白只留芯上一丝（NovaFx 规矩：不要大色块、不要一片白）
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D nz : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
uniform float power = 0.0;
uniform float gold = 0.0;
uniform float seed = 0.0;
uniform float tier = 0.0;
uniform float layer = 0.0;
uniform vec3 sig = vec3(1.0);
uniform float sig_k = 0.0;
varying float v_z;
varying float v_a;

vec3 enc(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c * 0.85;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

// 五段色温：x 0 = 最冷的尾烟边 → 1 = 芯上一丝白
vec3 ramp(float x, float g) {
	vec3 b0 = mix(vec3(0.20, 0.05, 0.55), vec3(0.50, 0.05, 0.02), g);
	vec3 b1 = mix(vec3(0.08, 0.26, 1.00), vec3(1.00, 0.26, 0.02), g);
	vec3 b2 = mix(vec3(0.10, 0.66, 1.00), vec3(1.00, 0.58, 0.08), g);
	vec3 b3 = mix(vec3(0.55, 0.92, 1.00), vec3(1.00, 0.88, 0.42), g);
	vec3 b4 = vec3(1.0, 1.0, 1.0);
	float s = clamp(x, 0.0, 1.0) * 4.0;
	if (s < 1.0) return mix(b0, b1, s);
	if (s < 2.0) return mix(b1, b2, s - 1.0);
	if (s < 3.0) return mix(b2, b3, s - 2.0);
	return mix(b3, b4, s - 3.0);
}

void vertex() {
	v_z = UV.y;                       // 0 喷口 → 1 尾尖
	v_a = UV.x;
	float n = textureLod(nz, vec2(UV.x + seed, v_z * 0.45 - t * 2.6), 0.0).r - 0.5;
	float wide;
	if (layer < 0.5) {
		wide = mix(0.92, 1.30, smoothstep(0.0, 0.16, v_z)) * (1.0 - v_z * sqrt(max(v_z, 0.0)));
		VERTEX.xy *= wide * (1.0 + n * 0.75 * v_z) * (0.55 + 0.45 * power);
	} else {
		// 焰芯：细、直，马赫菱那几节微微鼓一下
		float dia = 0.5 + 0.5 * cos(v_z * (7.0 + 2.0 * tier) * 6.2831853);
		wide = (1.0 - smoothstep(0.0, 1.0, v_z)) * (0.80 + 0.22 * dia);
		VERTEX.xy *= wide * (0.7 + 0.3 * power);
	}
	VERTEX.z *= power * (0.88 + 0.12 * sin(t * 47.0 + seed * 9.0));
	VERTEX.xy += vec2(sin(t * 31.0 + v_z * 7.0), cos(t * 27.0 + v_z * 6.0)) * 0.03 * v_z * v_z * (1.0 - layer);
}

void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.001, 1.0);
	vec3 col;
	if (layer < 0.5) {
		float n1 = texture(nz, vec2(v_a * 2.0 + seed, v_z * 0.8 - t * 3.6)).b;
		float n2 = texture(nz, vec2(v_a + seed * 2.0, v_z * 0.35 - t * 2.2)).r;
		// 顺着喷流的细丝：高频、拉得很长，一根根地亮
		float fil = texture(nz, vec2(v_a * 7.0 + seed * 3.0, v_z * 0.55 - t * 5.2)).g;
		float fine = smoothstep(0.52, 0.86, fil);
		float edge = smoothstep(0.04, 0.70, f);
		float cut = 1.0 - smoothstep(0.30, 1.0, v_z + (0.5 - n2) * 0.85);
		float tear = smoothstep(0.30, 0.64, n1 + (1.0 - v_z) * 0.55);
		float body = edge * cut * tear * (0.55 + 0.75 * fine);
		// 热度：离芯近、离喷口近就热；细丝更热一点
		float heat = f * f * (1.0 - v_z) * 1.05 + fine * 0.22 * (1.0 - v_z) - v_z * 0.18;
		col = enc(ramp(heat, gold)) * body * 1.35;
		// 签名边色：只染最外一圈（f 小 = 侧面掠过的那层），不盖芯
		float rim = (1.0 - smoothstep(0.08, 0.55, f)) * body;
		col += enc(sig) * rim * sig_k * 0.9;
	} else {
		// 焰芯：一根亮芯 + 钉在喷口后面的马赫菱（位置不随时间跑，只轻轻抖亮度）
		float core = pow(f, 2.2) * (1.0 - smoothstep(0.05, 0.85, v_z));
		float k = 7.0 + 2.0 * tier;
		float ph = v_z * k;
		float dia = pow(0.5 + 0.5 * cos(ph * 6.2831853), 6.0) * smoothstep(0.04, 0.12, v_z) * (1.0 - smoothstep(0.30 + 0.08 * tier, 0.80, v_z));
		float flick = 0.85 + 0.15 * sin(t * 61.0 + floor(ph) * 2.1);
		float x = 0.62 + 0.38 * dia + 0.18 * core;
		col = enc(ramp(x, gold)) * (core * 0.55 + dia * pow(f, 1.4) * 1.1 * flick);
	}
	ALBEDO = col * smoothstep(0.0, 0.15, power);
}
