// TB-01 瞄准线 / 预警线（细圆筒，UV.y 沿线）：一截截往前跑的硬边短划，fill 0 → 1 从起点长到终点。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 col : source_color = vec4(1.0, 0.5, 0.1, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.95, 0.7, 1.0);
uniform float fill = 1.0;
uniform float dashes = 24.0;
uniform float t = 0.0;
uniform float solid = 0.0;      // 1 = 不断开（快打出来的那一下整条亮）

void fragment() {
	if (UV.y > fill) {
		discard;
	}
	float d = fract(UV.y * dashes - t * 3.0);
	if (solid < 0.5 && d > 0.6) {
		discard;
	}
	ALBEDO = (UV.y > fill - 0.04 || solid > 0.5) ? hot.rgb : col.rgb;
}
