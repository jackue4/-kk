// SF-BOSS 地上的一条道（凝视要扫过 / 晶刃要飞过）：两条利落的细边 + 顺着走的一排竖瞳，中间几乎透明（不糊地面）；
// 从头往尾涨（fill），涨满 = 打下来；金 → 红。平面网格 x = 横、z = 纵，尺寸用 w / len（米）算，线粗不跟着拉伸。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float w = 4.0;
uniform float len = 40.0;
uniform float fill = 0.0;
uniform float fade = 0.0;
uniform float t = 0.0;
uniform vec3 c_gold : source_color = vec3(1.0, 0.78, 0.26);
uniform vec3 c_red : source_color = vec3(1.0, 0.08, 0.20);

void fragment() {
	float x = (UV.x - 0.5) * w;
	float y = UV.y * len;
	float hx = w * 0.5;
	float px = fwidth(x) + 0.0001;
	float lw = max(0.10, px * 1.2);
	float app = smoothstep(0.0, 0.12, fill);
	float head = fill * len * 1.02;
	float on = step(y, head);
	vec3 c = mix(c_gold, c_red, smoothstep(0.45, 0.95, fill));
	float ed = 1.0 - smoothstep(lw, lw + px * 1.5, abs(abs(x) - (hx - lw)));
	float ed2 = (1.0 - smoothstep(lw * 0.4, lw * 0.4 + px * 1.5, abs(abs(x) - hx * 0.80))) * step(0.5, fract(y * 0.4 - t * 0.6)) * 0.6;
	// 竖瞳：每 5 米一只，往前走
	float yy = y / 5.0 - t * 1.1;
	vec2 q = vec2(x / (hx * 0.62), (fract(yy) - 0.5) * 5.0 / (hx * 0.62) * 1.0);
	float al = (1.0 - abs(q.x)) * 0.42 - abs(q.y);
	float pw = fwidth(al) + 0.0001;
	float eye = (1.0 - smoothstep(0.03, 0.03 + pw * 1.5, abs(al))) * step(abs(q.x), 1.0);
	float pu = smoothstep(-pw, pw, 0.30 - abs(q.y) - abs(q.x) * 4.0);
	float front = exp(-abs(y - head) * 0.9) * step(y, head + 0.2);
	float k = ed * (0.35 + 0.65 * on) + (ed2 + eye * 0.7 + pu * 0.9) * on + front * 0.7;
	float base = 0.10 * on;
	float end = smoothstep(0.0, 1.5, y) * smoothstep(len, len - 1.5, y);
	k *= app * (1.0 - fade) * end;
	ALBEDO = (c * 1.25 * min(k, 1.2) + c * base * app * (1.0 - fade) * end);
	ALPHA = clamp(k * 0.75 + base * app * (1.0 - fade) * end, 0.0, 0.9);
}
