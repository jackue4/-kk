// 一道闪电（顶点在 CPU 里折好的细带）：芯白、边染色，k 0 → 1 断成几截灭掉。UV.x 沿长、UV.y 横
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 col : source_color = vec4(0.6, 0.35, 1.0, 1.0);
uniform float k = 0.0;
uniform float seed = 0.0;
void fragment() {
	float x = abs(UV.y - 0.5) * 2.0;
	float br = fract(sin(floor(UV.x * 22.0) * 127.1 + seed) * 43758.5);
	float on = step(k, 0.35 + br * 0.65);
	float a = exp(-x * x * 26.0) * 1.3 + exp(-x * x * 4.0) * 0.4 * (1.0 - x);
	ALBEDO = mix(col.rgb, vec3(1.0), exp(-x * x * 40.0)) * a * on * (1.0 - k * 0.6);
}
