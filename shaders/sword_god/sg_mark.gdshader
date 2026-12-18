// 名剑的标记：一线很细的光从剑柄往天上去（远处找得到），它盯上哪柄哪柄的就亮、往上流得快。竖着的四边形，顶点里转向镜头。
shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 col : source_color = vec4(1.0);
uniform float k = 0.5;         // 亮度
uniform float want = 0.0;      // 1 = 它正奔这柄来
uniform float len = 30.0;
uniform float wid = 0.5;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - o;
	vec3 r = normalize(vec3(to.z, 0.0, -to.x));
	float d = length(to);
	float w = max(wid * (1.0 + want * 0.8), d * 0.006);
	vec3 p = o + r * VERTEX.x * w + vec3(0.0, (VERTEX.y + 0.5) * len, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float y = 1.0 - UV.y;
	float x = abs(UV.x - 0.5) * 2.0;
	float core = exp(-x * x * 90.0) + exp(-x * x * 9.0) * 0.16;
	float run = smoothstep(0.80, 1.0, sin(y * 26.0 - TIME * mix(3.0, 15.0, want)) * 0.5 + 0.5);
	float a = core * pow(max(1.0 - y, 0.0), 1.7) * smoothstep(0.0, 0.02, y) * (0.55 + run * (0.35 + want));
	ALBEDO = mix(col.rgb, vec3(1.0), exp(-x * x * 160.0) * 0.6) * a * k;
}
