// 苍鸿（剑）觉醒终结「一剑开天门」（2026-12-14，scripts/heroes/cg_gate.gd）：一团柔光 / 一线光 / 十字星。
// 全是柔的，没有轮廓线。
//   beam = 0  一团：从正中往外按 soft 次方淡掉，里面 c_in、外面 c_out；rays > 0 带一圈往外放射的丝；
//             wave > 0 边缘像火焰一样一鼓一鼓（第五版：蓄力每一段炸开的那一圈光）；
//             star > 0 叠一颗十字星（第五版，照负责人给的视频一：剑上一闪 —— 横的那一道长、竖的短，正中一颗亮点）
//   beam = 1  一线：面片的长轴是光的走向（脚本摆位），横着是白芯 + 光晕，两头淡出
//   bill = 1  永远正对镜头（顶点里转）；一线光和脚本自己摆朝向的给 0
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float beam = 0.0;
uniform float bill = 1.0;
uniform float alpha = 1.0;
uniform float soft = 2.0;
uniform float rays = 0.0;
uniform float wave = 0.0;
uniform float star = 0.0;
uniform float seed = 0.0;
uniform vec4 c_in : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_out : source_color = vec4(1.0, 0.05, 0.15, 1.0);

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

// 横向按 period 回绕的平滑值噪声（绕一圈接得上）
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
	vec3 col;
	float a;
	if (beam > 0.5) {
		float core = exp(-p.x * p.x * 420.0);
		float halo = exp(-p.x * p.x * 14.0);
		col = mix(c_out.rgb, c_in.rgb, clamp(core * 1.5, 0.0, 1.0));
		a = max(core, halo * 0.55);
		a *= smoothstep(0.0, 0.08, UV.y) * (1.0 - smoothstep(0.75, 1.0, 1.0 - UV.y));
	} else {
		float an = atan(p.y, p.x) / 6.2831853 + 0.5;
		float r = length(p);
		// 火焰一样的边：半径按方位角鼓出去 / 收回来，慢慢转着变
		float wv = vnoise_p(vec2(an * 9.0, TIME * 2.2 + seed * 7.0), 9.0) * 0.65 + vnoise_p(vec2(an * 23.0, TIME * 3.4 + seed * 3.0), 23.0) * 0.35;
		r *= 1.0 + wave * (0.5 - wv) * 0.9;
		float k = pow(clamp(1.0 - r, 0.0, 1.0), soft);
		float ry = vnoise_p(vec2(an * 64.0, r * 1.6 - TIME * 0.9 + seed * 9.0), 64.0);
		float ry2 = vnoise_p(vec2(an * 180.0, r * 2.4 - TIME * 1.7 + seed * 5.0), 180.0);
		float streak = mix(1.0, 0.35 + 0.9 * (ry * 0.6 + ry2 * 0.4), clamp(rays, 0.0, 1.0) * smoothstep(0.05, 0.4, r));
		col = mix(c_out.rgb, c_in.rgb, smoothstep(0.35, 0.95, k));
		a = k * streak;
		if (star > 0.001) {
			// 十字星：横的一道长而细，竖的短一些，四个斜角再各一道很短的；到面片边上淡没
			vec2 q = abs(p);
			float edge = 1.0 - smoothstep(0.7, 1.0, max(q.x, q.y));
			float sx = exp(-q.y * 90.0) * exp(-q.x * 2.4);
			float sy = exp(-q.x * 90.0) * exp(-q.y * 4.2);
			vec2 dq = abs(vec2(p.x + p.y, p.x - p.y)) * 0.7071;
			float sd = (exp(-dq.y * 110.0) + exp(-dq.x * 110.0)) * exp(-length(p) * 9.0) * 0.7;
			float pt = exp(-dot(p, p) * 700.0);
			float st = clamp(max(max(sx, sy), max(sd, pt)), 0.0, 1.0) * edge * star;
			col = mix(col, c_in.rgb, clamp(st * 1.4, 0.0, 1.0));
			a = max(a, st);
		}
	}
	ALBEDO = col;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
