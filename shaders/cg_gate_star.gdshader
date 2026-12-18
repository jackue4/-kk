// 苍鸿（剑）觉醒终结「一剑开天门」第十二版（2026-12-15，scripts/heroes/cg_gate.gd）：光柱四周的星星。
// 负责人给的图二：一颗颗横芒很长的十字星，底下各垂着一串大大小小往下滴的光珠；空处散着几小组斜着的短划。
// 全部一张 MultiMesh 画完，面片在顶点里正对镜头。实例变换只用原点；INSTANCE_CUSTOM = (哪一刻亮, 亮多久, 种类, 随机)，COLOR.r = 多大（米）。
//   种类 0 = 十字星 + 光珠；1 = 一组短划；2 = 只有一颗小星
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform float out_k = 0.0;                 // 整片收掉
uniform vec4 c_in : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 c_out : source_color = vec4(1.0, 0.55, 0.7, 1.0);
uniform vec4 c_deep : source_color = vec4(1.0, 0.08, 0.22, 1.0);

varying flat vec4 v_cus;
varying vec2 v_q;
varying flat float v_k;

float hash(float n) {
	return fract(sin(n * 12.9898 + 4.1414) * 43758.5453);
}

void vertex() {
	vec4 cus = INSTANCE_CUSTOM;
	float u = (now - cus.x) / max(cus.y, 1e-3);
	float k = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.7, 1.0, u)) * (1.0 - out_k);
	k *= step(0.0, u) * step(u, 1.0);
	float size = COLOR.r * 10.0;
	// 横 ±1，竖 +0.5 ~ −1.5（下面那一截给光珠）
	vec2 q = vec2((UV.x - 0.5) * 2.0, 0.5 - UV.y * 2.0);
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	VERTEX = k > 0.0 ? c + vec3(q * size, 0.0) : vec3(0.0, 0.0, 10.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_cus = cus;
	v_q = q;
	v_k = k;
}

float flare(vec2 q, float k) {
	vec2 a = abs(q);
	// 横芒 / 竖芒：越往外越细的一根针
	float sx = (1.0 - smoothstep(0.35, 1.0, a.y / max(0.034 * pow(max(1.0 - a.x / (0.95 * k), 0.0), 1.4), 1e-4))) * step(a.x, 0.95 * k);
	float sy = (1.0 - smoothstep(0.35, 1.0, a.x / max(0.034 * pow(max(1.0 - a.y / (0.36 * k), 0.0), 1.4), 1e-4))) * step(a.y, 0.36 * k);
	float pt = 1.0 - smoothstep(0.04, 0.085, length(q));
	return clamp(max(max(sx, sy), pt), 0.0, 1.0);
}

void fragment() {
	vec2 q = v_q;
	float sd = v_cus.w * 91.0;
	float age = now - v_cus.x;
	float tw = 0.8 + 0.2 * sin(age * 17.0 + sd);
	float a = 0.0;
	float wh = 0.0;
	if (v_cus.z < 0.5 || v_cus.z > 1.5) {
		float st = flare(q, tw);
		float gl = exp(-(q.x * q.x * 9.0 + q.y * q.y * 60.0)) * 0.42;
		a = max(st, gl);
		wh = st;
		if (v_cus.z < 0.5 && q.y < -0.04) {
			// 一串光珠：一格一颗，慢慢往下滴，越往下越稀越淡
			float yy = -q.y * 9.0 - age * 2.0;
			for (int i = 0; i < 2; i++) {
				float fi = float(i);
				float cell = floor(yy) + fi * 0.0;
				float h = hash(cell * 3.1 + sd + fi * 17.0);
				float cx = (hash(cell * 1.7 + sd + fi * 5.0) - 0.5) * 0.12 + 0.05 * sin(q.y * 5.0 + sd);
				float cy = 0.3 + 0.4 * hash(cell * 2.3 + sd + fi * 9.0);
				float rr = mix(0.12, 0.38, h * h);
				float d = length(vec2((q.x - cx) * 9.0, fract(yy) - cy));
				float on = step(0.3, hash(cell * 5.7 + sd + fi * 3.0)) * (0.55 + 0.45 * sin(age * 13.0 + cell * 2.0));
				float b = (1.0 - smoothstep(rr * 0.6, rr, d)) * on;
				float bg = exp(-d * d * 9.0) * 0.28 * on;
				float f = 1.0 - smoothstep(0.5, 1.3, -q.y);
				wh = max(wh, b * f);
				a = max(a, max(b, bg) * f);
			}
		}
	} else {
		// 几道平行的短划，斜着
		float cs = cos(0.5);
		float sn = sin(0.5);
		vec2 r = vec2(q.x * cs + q.y * sn, -q.x * sn + q.y * cs);
		float row = floor(r.y * 9.0);
		float h = hash(row + sd);
		float on = step(abs(row), 2.0) * step(0.25, h);
		float dx = abs(r.x - (h - 0.5) * 0.3) - (0.1 + 0.2 * hash(row * 2.0 + sd));
		float b = (1.0 - smoothstep(0.04, 0.1, abs(fract(r.y * 9.0) - 0.5))) * (1.0 - smoothstep(-0.06, 0.0, dx)) * on;
		a = b * 0.75;
		wh = b * 0.3;
	}
	vec3 col = mix(c_deep.rgb, c_out.rgb, smoothstep(0.1, 0.45, a));
	col = mix(col, c_in.rgb, smoothstep(0.35, 0.75, wh));
	ALBEDO = col;
	ALPHA = clamp(a * v_k, 0.0, 1.0);
}
