shader_type canvas_item;
// 穿门的转场（2026-12-11）：门的能量从门口往外张、吞满屏幕 → 门色的数据隧道（一圈圈往外走的环 + 一格格的光条），
// 正中一扇圆窗里是目的地 → 载入好了从正中再张开一个洞露出新世界。边都是硬边、两层（外圈 col2、里圈 col），不闪白。
uniform sampler2D pic : filter_linear, repeat_disable;
uniform vec4 rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec3 col = vec3(1.0, 0.3, 0.6);
uniform vec3 col2 = vec3(0.2, 0.9, 1.0);
uniform vec2 center = vec2(0.5);
uniform float outer = 0.0;        // 吞到多大（屏高为 1）
uniform float inner = -0.2;       // 洞开到多大
uniform float win_k = 1.0;        // 正中那扇圆窗多大
uniform float aspect = 1.777;
uniform float clock = 0.0;

float band(float x, float a, float b) {
	float fw = max(fwidth(x), 1e-5);
	return smoothstep(a - fw, a + fw, x) * (1.0 - smoothstep(b - fw, b + fw, x));
}

float h21(vec2 p) {
	ivec2 q = ivec2(floor(p));
	int n = q.x * 374761393 + q.y * 668265263;
	n = (n ^ (n >> 13)) * 1274126177;
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0;
}

void fragment() {
	vec2 ar = vec2(aspect, 1.0);
	vec2 d0 = (UV - center) * ar;
	float a0 = atan(d0.y, d0.x) / 6.2831853;
	float j = texture(noise_tex, vec2(a0 * 3.0, clock * 0.22)).r * 0.7 + texture(noise_tex, vec2(a0 * 8.0, 0.5 - clock * 0.4)).r * 0.3 - 0.5;
	float r0 = length(d0) + j * 0.16;
	vec2 d1 = (UV - vec2(0.5)) * ar;
	float a1 = atan(d1.y, d1.x) / 6.2831853;
	float j1 = texture(noise_tex, vec2(a1 * 3.0, 0.3 + clock * 0.22)).r * 0.7 + texture(noise_tex, vec2(a1 * 8.0, 0.8 - clock * 0.4)).r * 0.3 - 0.5;
	float r1 = length(d1) + j1 * 0.16;
	float fw = 0.004;
	float cov = (1.0 - smoothstep(outer - fw, outer + fw, r0)) * smoothstep(inner - fw, inner + fw, r1);
	// ---- 隧道：对数极坐标，往外走 ----
	float r = length(d1);
	float lr = log(max(r, 0.02)) * 1.5;
	float z = lr - clock * 0.55;
	vec3 c = mix(vec3(0.07, 0.09, 0.24), vec3(0.10, 0.14, 0.36), step(0.5, fract(z)));
	c = mix(c, col * 0.30 + vec3(0.05, 0.06, 0.18), smoothstep(0.75, 0.12, r));
	// 环上的线
	c = mix(c, mix(col, col2, step(0.5, fract(z * 0.5))), band(fract(z), 0.02, 0.06));
	// 光条：按角度分格，各走各的
	float n = 48.0;
	float ca = a1 * n;
	float id = floor(ca);
	float sp = 0.7 + 1.1 * h21(vec2(id, 3.0));
	float zz = lr * 0.8 - clock * sp + h21(vec2(id, 7.0)) * 5.0;
	float cell = h21(vec2(id, floor(zz) + 40.0));
	float st = step(0.72, cell) * band(fract(ca), 0.36, 0.64) * band(fract(zz), 0.1, 0.1 + 0.5 * h21(vec2(id, 9.0)));
	c = mix(c, mix(col, col2, step(0.5, h21(vec2(id, 11.0)))), st * smoothstep(0.16, 0.4, r));
	// ---- 正中的圆窗 ----
	float wr = 0.265 * win_k;
	vec2 wc = d1 - vec2(0.0, -0.085);
	float w = length(wc);
	float wa = atan(wc.y, wc.x) / 6.2831853;
	float wj = (texture(noise_tex, vec2(wa * 4.0, clock * 0.15)).r - 0.5) * 0.05;
	if (win_k > 0.02) {
		float halo = band(w, wr + 0.010, wr + 0.016) + band(w, wr + 0.034, wr + 0.046) * step(0.5, fract(wa * 16.0 + clock * 0.06)) + band(w, wr + 0.062, wr + 0.065);
		c = mix(c, vec3(0.07, 0.09, 0.24), 1.0 - smoothstep(wr + 0.008, wr + 0.012, w));
		c = mix(c, mix(col2, vec3(1.0), 0.15), clamp(halo, 0.0, 1.0));
		vec2 uv = wc / wr * 0.46 * (1.0 - 0.05 * sin(clock * 0.6)) + 0.5;
		vec3 pc = texture(pic, rect.xy + clamp(uv, vec2(0.01), vec2(0.99)) * rect.zw).rgb;
		float ww = w + wj;
		pc = mix(pc, col2, smoothstep(wr * 0.86, wr * 0.86 + 0.003, ww));
		pc = mix(pc, col, smoothstep(wr * 0.93, wr * 0.93 + 0.003, ww));
		c = mix(c, pc, 1.0 - smoothstep(wr - 0.002, wr + 0.001, w));
	}
	// ---- 两道张开的边 ----
	float e0 = outer - r0;
	c = mix(c, col2, 1.0 - smoothstep(0.055, 0.058, e0));
	c = mix(c, col, 1.0 - smoothstep(0.030, 0.033, e0));
	c = mix(c, vec3(1.0), 1.0 - smoothstep(0.008, 0.011, e0));
	float e1 = r1 - inner;
	c = mix(c, col2, 1.0 - smoothstep(0.055, 0.058, e1));
	c = mix(c, col, 1.0 - smoothstep(0.030, 0.033, e1));
	c = mix(c, vec3(1.0), 1.0 - smoothstep(0.008, 0.011, e1));
	COLOR = vec4(c, cov);
}
