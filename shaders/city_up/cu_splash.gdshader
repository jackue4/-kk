shader_type spatial;
// CU-01 雨夜 · 地上的雨点溅开：平放在 ground_y（cu_rain.gd 每 0.25 秒按镜头脚下的地面高度更新）的一圈圈小涟漪，
// 每个实例 0.55 秒一轮、换位置再来。只画一圈细环 + 中间一个小白点，不做反射、不压暗地面（压暗在地面材质 pave_dim 里）。
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never, fog_disabled;

uniform float amount = 1.0;
uniform float ground_y = 0.0;
uniform float radius = 14.0;               // 镜头周围多大一圈
uniform vec3 col = vec3(0.80, 0.90, 1.0);
uniform float alpha = 0.36;
varying float v_t;
varying float v_a;

float sh(float n) { return fract(sin(n * 78.233) * 43758.5453); }

void vertex() {
	float id = float(INSTANCE_ID);
	float per = mix(0.45, 0.7, sh(id + 1.3));
	float ph = TIME / per + sh(id + 5.1);
	float cyc = floor(ph);
	v_t = fract(ph);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	// 每一轮换个位置：以镜头为中心的圆里随机（离得近的多一些）
	float r = radius * sqrt(sh(id * 1.7 + cyc * 3.13));
	float a = 6.2832 * sh(id * 2.9 + cyc * 7.77);
	vec3 c = vec3(cam.x + cos(a) * r, ground_y + 0.03, cam.z + sin(a) * r);
	float sz = mix(0.12, 0.30, sh(id + 9.0)) * (0.3 + v_t);
	vec3 wp = c + vec3(VERTEX.x, 0.0, VERTEX.y) * sz * 2.0;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	v_a = step(sh(id + 17.0), amount) * (1.0 - smoothstep(0.6, 1.0, r / radius));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float ring = 1.0 - smoothstep(0.0, 0.16, abs(d - 0.78));
	float dot_ = (1.0 - smoothstep(0.0, 0.22, d)) * (1.0 - smoothstep(0.0, 0.25, v_t));
	float fade = 1.0 - v_t;
	ALBEDO = col;
	ALPHA = v_a * (ring * fade * fade + dot_) * alpha;
}
