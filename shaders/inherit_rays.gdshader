shader_type canvas_item;
render_mode blend_add;
// 出卡爆光（2026-11-26，scripts/inherit/reveal_fx.gd 用）：卡后面一圈放射光——两层粗细不一的光条反向慢转 +
// 沿光条往外窜的流光 + 中心一团光核。挂在一块正方形 ColorRect 上（加色），四角自然收到 0（光条到 reach 就没了）。
// 天阶紫光条 / 神阶金光（col_a → col_b 从里到外）；power 控整体浓淡，reach 控光条伸多远（爆开时从 0.2 冲到 1）。
// 不读屏幕；噪声查 fx/cine/cine_noise.png（G 一格一个随机数 = 一根光条的亮度，R 平滑 fbm = 光条抖动）；时间用脚本喂的 t。

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_a : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform vec4 col_b : source_color = vec4(1.0, 0.4, 0.12, 1.0);
uniform float power = 0.0;
uniform float reach = 1.0;
uniform float core = 1.0;
uniform float streak = 1.0;
uniform float t = 0.0;
uniform float rot = 0.0;                      // 转了多少圈（脚本里按转速累加，转速变了也不跳）
uniform float seed = 0.0;


void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0;
	float a = atan(p.y, p.x) / TAU + 0.5;
	float v1 = textureLod(noise_tex, vec2(fract(a + rot), 0.13 + seed), 0.0).g;
	float v2 = textureLod(noise_tex, vec2(fract(a * 0.5 - rot * 0.6), 0.61 + seed), 0.0).g;
	float w = textureLod(noise_tex, vec2(a * 2.0, r * 0.35 - t * 0.05), 0.0).r;
	float rays = pow(v1, 3.2) * 1.1 + pow(v2, 2.4) * 0.55;
	rays *= 0.75 + 0.5 * w;
	// 往外窜的流光
	float s = fract(r * 2.1 - t * 1.25 + v1 * 3.0);
	float st = smoothstep(0.0, 0.06, s) * (1.0 - smoothstep(0.06, 0.42, s));
	rays *= mix(1.0, 0.45 + st * 1.6, streak);
	float fall = (1.0 - smoothstep(0.0, max(reach, 0.01), r)) * smoothstep(0.02, 0.12, r);
	float c = exp(-r * r * 22.0) * core;
	vec3 col = mix(col_a.rgb, col_b.rgb, smoothstep(0.0, 0.85, r / max(reach, 0.01)));
	vec3 o = col * (rays * fall * 0.9 + c) + vec3(1.0) * c * 0.35;
	COLOR = vec4(o * power, 1.0);
}
