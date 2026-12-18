// SF-BOSS 天裂崩出来的晶片：三角薄片，丁香紫的半透明面、亮边，慢慢翻。MultiMesh。
// UV.x：到边的距离（0 = 边）；INSTANCE_CUSTOM：r = 种子、g = 翻多快、b = 先后、a > 0.5 = 黑石头
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
uniform float k = 1.0;
uniform float out_k = 0.0;             // 炸开那一下往外飞多远（0~1）
uniform vec3 hub = vec3(0.0);          // 从哪炸出来
uniform vec3 c_ink : source_color = vec3(0.06, 0.04, 0.15);
uniform vec3 c_vio : source_color = vec3(0.48, 0.32, 1.0);
uniform vec3 c_lil : source_color = vec3(0.82, 0.74, 1.0);

varying flat vec4 v_c;
varying vec3 v_p;

vec3 rot(vec3 v, vec3 a, float w) {
	return v * cos(w) + cross(a, v) * sin(w) + a * dot(a, v) * (1.0 - cos(w));
}

void vertex() {
	v_c = INSTANCE_CUSTOM;
	vec3 ax = normalize(vec3(sin(v_c.r * 61.0), cos(v_c.r * 97.0), sin(v_c.r * 137.0)) + vec3(0.01, 0.02, 0.0));
	float sc = length(MODEL_MATRIX[0].xyz) * smoothstep(0.0, 0.35, k * 1.4 - v_c.b * 0.4);
	vec3 o = MODEL_MATRIX[3].xyz;
	o = mix(hub, o, 1.0 - pow(1.0 - clamp(out_k, 0.0, 1.0), 3.0));
	o.y += sin(t * 0.35 + v_c.r * 50.0) * sc * 0.5;
	vec3 v = VERTEX * mix(vec3(1.0), vec3(0.75, 0.7, 3.4), step(0.5, v_c.a));
	vec3 w = o + rot(v, ax, v_c.r * 20.0 + t * (0.15 + v_c.g * 0.6)) * sc;
	vec4 c = VIEW_MATRIX * vec4(w, 1.0);
	v_p = c.xyz;
	POSITION = PROJECTION_MATRIX * c;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(v_p), dFdy(v_p)));
	float fr = abs(n.z);
	float ed = smoothstep(0.10, 0.0, UV.x);
	float g = texture(nz_a, n.xy * 0.5 + v_c.r).r;
	if (v_c.a > 0.5) {
		ALBEDO = c_ink * (0.35 + 1.1 * smoothstep(-0.2, 0.9, n.y)) + c_vio * (pow(1.0 - fr, 3.0) * 0.4 + ed * 0.12);
		ALPHA = 1.0;
	} else {
		float lum = smoothstep(0.30, 0.75, g);
		vec3 col = mix(c_vio * 0.38, c_lil * 0.85, lum) * 0.62;
		col += c_lil * (ed * 1.0 + pow(1.0 - fr, 4.0) * 0.5);
		ALBEDO = col;
		ALPHA = 0.62 + 0.3 * ed;
	}
}
