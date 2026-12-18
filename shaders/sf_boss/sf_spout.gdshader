// SF-BOSS 登场：海水被黑洞抽上去的一条水龙卷（se_gate.gd）。网格 = nv 的开口圆筒（半径 1、y 0~1），顶点里弯成从海面到黑洞的一条，
// 下粗上细、绕着自己拧；画出来是一丝丝往上跑的水，不是一根实心柱。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform vec3 foot = vec3(0.0);
uniform vec3 hub = vec3(0.0, 100.0, 0.0);
uniform vec3 bow = vec3(0.0);                 // 中段往哪弓
uniform float r0 = 30.0;
uniform float k = 0.0;                        // 抽上去多少（0~1）
uniform float off = 0.0;                      // 断了：从下往上收走
uniform float t = 0.0;
uniform float sd = 0.0;

varying vec2 v_q;

void vertex() {
	float y = VERTEX.y;
	float a = UV.x * 6.2831853;
	vec3 c = mix(foot, hub, y) + bow * sin(y * 3.1416) + vec3(sin(y * 7.0 - t * 2.2 + sd), 0.0, cos(y * 6.0 - t * 1.9 + sd)) * r0 * 0.28 * y * (1.0 - y) * 4.0 * 0.5;
	float r = r0 * (0.16 + 1.0 * pow(1.0 - y, 3.2)) * mix(1.0, 0.25, smoothstep(0.8, 1.0, y));
	r *= 1.0 + 0.14 * sin(a * 3.0 + y * 16.0 - t * 5.0);
	v_q = vec2(UV.x, y);
	VERTEX = c + vec3(cos(a), 0.0, sin(a)) * r;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(VERTEX, 1.0));
}

void fragment() {
	float y = v_q.y;
	float n1 = texture(nz_b, vec2(v_q.x * 2.0 + y * 1.6 - t * 0.35 + sd, y * 1.1 - t * 0.75)).r;
	float n2 = texture(nz_a, vec2(v_q.x * 5.0 + y * 3.6 - t * 0.60, y * 0.9 - t * 1.25 + sd)).r;
	float f = n1 * 0.55 + n2 * 0.5;
	float st = smoothstep(0.50, 0.66, f);
	float br = smoothstep(0.64, 0.76, f);
	float on = smoothstep(k, k - 0.12, y) * smoothstep(off - 0.1, off + 0.05, y) * smoothstep(0.0, 0.03, y + 0.02) * smoothstep(1.0, 0.92, y);
	vec3 c = mix(vec3(0.16, 0.30, 0.62), vec3(0.55, 0.78, 1.0), br);
	c = mix(c, vec3(0.95, 0.97, 1.0), smoothstep(0.76, 0.88, f));
	c = mix(c, c * vec3(0.95, 0.6, 1.25) + vec3(0.10, 0.0, 0.16), smoothstep(0.45, 1.0, y));
	float a = (0.22 + 0.72 * st) * on;
	if (a < 0.01) {
		discard;
	}
	if (OUTPUT_IS_SRGB) {
		c = c * 1.7 + 0.04;
	}
	ALBEDO = c * a;
	ALPHA = a * 0.9;
}
