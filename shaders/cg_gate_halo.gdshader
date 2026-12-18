// 苍鸿（剑）觉醒终结「一剑开天门」第十二版（2026-12-15，scripts/heroes/cg_gate.gd）：光柱外面套着的光圈。
// 负责人给的图二：像毛笔甩出来的一圈 —— 一段粗一段细、有断口、旁边跟着一根更细的；真的绕在柱子外面（后半圈被柱子挡住）。
// 平放的面片。cut = 1 只画靠镜头的那半圈（排在柱子后面画），−1 只画背后那半圈（排在柱子前面画），0 整圈。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float alpha = 1.0;
uniform float radius = 0.86;
uniform float thick = 0.03;
uniform float arc = 0.86;                  // 占一圈的几成
uniform float spin = 0.0;
uniform float cut = 0.0;
uniform float seed = 0.0;
uniform vec4 c_in : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_out : source_color = vec4(1.0, 0.45, 0.62, 1.0);
uniform vec4 c_deep : source_color = vec4(1.0, 0.05, 0.16, 1.0);

varying float v_side;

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

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash1(i.x, i.y);
	float b = hash1(i.x + 1.0, i.y);
	float c = hash1(i.x, i.y + 1.0);
	float d = hash1(i.x + 1.0, i.y + 1.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	v_side = dot(wp.xz - o.xz, normalize(CAMERA_POSITION_WORLD.xz - o.xz + vec2(1e-4)));
}

void fragment() {
	if (v_side * cut < 0.0) {
		discard;
	}
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0 || r < radius - 0.3) {
		discard;
	}
	float an = fract(atan(p.y, p.x) / 6.2831853 + 0.5 - spin);
	float u = an / max(arc, 1e-3);          // 沿这一笔走到几成（0 起笔 → 1 收笔）
	float so = seed * 31.0;
	float ends = smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.86, 1.0, u));
	// 粗细：起笔细、中间压下去、收笔带飞白
	float press = 0.3 + 0.7 * pow(max(sin(clamp(u, 0.0, 1.0) * 3.14159), 0.0), 0.8) * (0.55 + 0.6 * vnoise(vec2(u * 5.0 + so, 1.0)));
	float w = thick * press;
	float wob = (vnoise(vec2(u * 4.0 + so, 6.0)) - 0.5) * 0.02;
	float d = r - radius - wob;
	float bristle = vnoise(vec2(u * 9.0 + so, d / thick * 5.0 + 20.0));
	float body = 1.0 - smoothstep(w * 0.55, w, abs(d) + (bristle - 0.5) * w * 0.9);
	float core = 1.0 - smoothstep(0.0, w * 0.5, abs(d));
	// 旁边跟着的细丝：和主笔时远时近
	float off = thick * (1.5 + 1.4 * vnoise(vec2(u * 3.0 + so, 11.0)));
	float l2 = (1.0 - smoothstep(thick * 0.05, thick * 0.2, abs(d + off))) * smoothstep(0.15, 0.4, u) * (1.0 - smoothstep(0.7, 0.95, u));
	float halo = exp(-d * d / (thick * thick * 5.0)) * 0.3;
	vec3 col = mix(c_deep.rgb, c_out.rgb, max(body, l2));
	col = mix(col, c_in.rgb, max(core, smoothstep(0.7, 0.9, bristle) * body * 0.7));
	float a = max(max(body, halo), l2 * 0.75) * ends * step(u, 1.0);
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
