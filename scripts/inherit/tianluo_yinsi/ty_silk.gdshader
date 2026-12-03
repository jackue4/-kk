// 天罗银丝（2026-12-02，scripts/inherit/tianluo_yinsi/ty_fx.gd）的丝 / 网 / 茧共用一个着色器：
//   横截面三档硬边色阶（动漫渲染）：钢蓝深芯（中间）→ 银白外沿 → 墨边（最外一道，白格子地上靠它读出一根线）；沿长度一道硬边流光（flow）往前跑；
//   glow = 整根发亮（收网前那 0.3 秒、绷紧的丝）；fade 1 → 0 = 沿长度断成一节一节没掉（「断成一地银屑」）。
//   strand = 1：单根丝（节点的 z 轴 = 丝的方向、xy = 横截面）—— 远了按距离加宽（8 米外开始，最多 3.5 倍），手机上远处的丝也看得见；
//   strand = 0：烘好的网 / 茧（很多段拼在一个网格里），不加宽。
// 不读屏幕、不采噪声：手机档便宜。颜色都是 source_color（兼容渲染器不手写 gamma）。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec4 col_core : source_color = vec4(0.45, 0.62, 0.90, 1.0);
uniform vec4 col_edge : source_color = vec4(0.82, 0.86, 0.92, 1.0);
uniform vec4 col_hi : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 col_ink : source_color = vec4(0.03, 0.04, 0.07, 1.0);
uniform float glow = 0.0;
uniform float flow = 1.0;
uniform float fade = 1.0;
uniform float strand = 0.0;
uniform float seg_n = 14.0;

void vertex() {
	if (strand > 0.5) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float d = length(wp - CAMERA_POSITION_WORLD);
		VERTEX.xy *= clamp(d / 8.0, 1.0, 3.5);
	}
}

void fragment() {
	if (fade < 0.999) {
		float cell = floor(UV.x * seg_n);
		float h = fract(sin(cell * 12.9898 + 4.1) * 43758.5453);
		if (h >= fade) {
			discard;
		}
	}
	float e = abs(UV.y - 0.5) * 2.0;          // 0 中间 … 1 边
	// 动漫渲染（2026-12-02 统一风格）：三档硬边色阶 —— 钢蓝芯占一半宽 → 银白外沿（中间一道细白高光）→ 墨边，阶与阶之间不渐变
	vec3 c = col_core.rgb * 0.85;
	c = mix(c, col_edge.rgb, step(0.5, e));
	c = mix(c, col_hi.rgb, step(0.54, e) * step(e, 0.62) * 0.85);
	c = mix(c, col_ink.rgb, step(0.72, e));
	// 沿长度往前跑的一道白（硬边）
	float band = step(0.9, sin((UV.x * 3.0 - TIME * 1.6) * 6.2831853) * 0.5 + 0.5);
	c = mix(c, col_hi.rgb, band * flow * 0.6 * step(e, 0.72));
	c = mix(c, col_hi.rgb, clamp(glow, 0.0, 1.0) * 0.6 * step(e, 0.72));
	ALBEDO = c;
}
