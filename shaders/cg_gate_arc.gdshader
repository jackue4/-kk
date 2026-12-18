// 苍鸿（剑）觉醒终结「一剑开天门」第五版（2026-12-14 夜，scripts/heroes/cg_gate.gd）：一道弧光 / 一圈光环。
// 负责人给的视频一：蓄力第二段，几道品红的月牙绕着剑上那颗星旋；视频二结尾：火柱外面套着两圈斜着的金环、砸到底时一圈带芒的冲击环。
// 一张面片上按到正中的距离和方位角画（和 cg_gate_silk 一个路子：没有硬边，沿弧拉长的丝）：
//   radius / thick  环在面片半宽的几成处、多粗
//   arc    占一圈的几成（1 = 整圈；< 1 = 月牙：头粗而亮、尾巴收细淡没）
//   spin   转到哪了（圈）—— 脚本每帧给
//   bill   1 = 永远正对镜头；0 = 脚本自己摆朝向（平躺 / 斜着的环）
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float bill = 1.0;
uniform float alpha = 1.0;
uniform float radius = 0.8;
uniform float thick = 0.1;
uniform float arc = 1.0;
uniform float spin = 0.0;
uniform float seed = 0.0;
uniform vec4 c_in : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_out : source_color = vec4(1.0, 0.2, 0.9, 1.0);

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash1(float a, float b) {
	return float(hash_u(uint(int(a) + 8192) * 1973u + uint(int(b) + 8192) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

float vnoise_p(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x0 = mod(i.x, period);
	float x1 = mod(i.x + 1.0, period);
	float a = hash1(x0, i.y);
	float b = hash1(x1, i.y);
	float c = hash1(x0, i.y + 1.0);
	float d = hash1(x1, i.y + 1.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	if (bill > 0.5) {
		mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		MODELVIEW_MATRIX = mat4(vec4(sx, 0.0, 0.0, 0.0), vec4(0.0, sy, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), mv[3]);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float an = fract(atan(p.y, p.x) / 6.2831853 + 0.5 - spin);
	// 月牙：沿弧从尾（0）到头（1）
	float full = step(0.999, arc);
	float along = an / max(arc, 1e-3);
	float in_arc = mix((1.0 - smoothstep(0.96, 1.0, along)) * smoothstep(0.0, 0.05, along), 1.0, full);
	float taper = mix(pow(clamp(along, 0.0, 1.0), 0.75), 1.0, full);
	// 沿弧拉长的丝（径向密、沿弧稀）
	float silk = vnoise_p(vec2(an * 14.0, r * 70.0 + seed * 31.0), 14.0);
	float hair = vnoise_p(vec2(an * 40.0, r * 190.0 + seed * 17.0), 40.0);
	float strand = silk * 0.6 + hair * 0.4;
	float w = max(thick * taper, 1e-4);
	float d = abs(r - radius);
	float core = 1.0 - smoothstep(0.0, w * 0.3, d);
	float body = 1.0 - smoothstep(w * 0.2, w, d + (strand - 0.5) * w * 0.7);
	float halo = exp(-d * d / (w * w * 6.0)) * 0.3;
	vec3 col = mix(c_out.rgb, c_in.rgb, clamp(core + smoothstep(0.78, 0.95, hair) * body * 0.6, 0.0, 1.0));
	float a = max(body * (0.45 + 0.55 * strand), max(core, halo)) * in_arc * mix(0.25 + 0.75 * taper, 1.0, full);
	a *= 1.0 - smoothstep(0.92, 1.0, r);
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
