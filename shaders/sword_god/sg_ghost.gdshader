// 万剑的虚影（MultiMesh）：半透明的剑形 —— 边缘一圈冷光、剑身里有光往下淌、剑柄那头散成丝。模型总高 1、剑尖在 y = 0。
// 每柄沿自己的轴斜着砸下来（轴 = 实例的 Y），落地一颤。INSTANCE_CUSTOM：x 第几秒落地，y 随机，z 浓淡，w 高（米）
shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_back, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float clk = -1.0;
uniform float lift = -1.0;
uniform float near_k = 1.8;
uniform float gone = 0.0;
uniform float wake = 0.0;          // 全场的剑一起亮（大招前）
uniform vec3 g_tip;
uniform vec3 g_dir = vec3(0.0, 1.0, 0.0);
uniform float g_len = 200.0;
uniform vec4 hue : source_color = vec4(0.62, 0.5, 1.0, 1.0);
uniform vec4 hot_c : source_color = vec4(1.0, 0.92, 1.0, 1.0);
uniform vec4 deep : source_color = vec4(0.16, 0.08, 0.45, 1.0);

varying vec3 wn;
varying vec4 cu;
varying float yy;
varying float hot;

void vertex() {
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 up = MODEL_MATRIX[1].xyz / h;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wn /= max(length(wn), 1e-4);
	cu = INSTANCE_CUSTOM;
	yy = VERTEX.y;
	hot = 0.0;
	float s = clk - INSTANCE_CUSTOM.x;
	if (clk < 0.0 || s < -1.5) {
		w = o;
	} else if (s < 0.0) {
		float v = 170.0 + 190.0 * INSTANCE_CUSTOM.y;                  // 快慢不一
		w += up * (-s * v);
		w += up * VERTEX.y * h * (1.2 + 2.2 * INSTANCE_CUSTOM.y) * smoothstep(0.0, 0.05, -s);
		hot = 1.0;
	} else {
		float q = exp(-s * 5.0);
		w += normalize(MODEL_MATRIX[0].xyz) * sin(s * 42.0) * q * VERTEX.y * h * 0.05;
		hot = exp(-s * 1.4);
	}
	if (lift >= 0.0) {
		float l = lift - INSTANCE_CUSTOM.y * 1.5;
		if (l > 0.0) {
			float a = clamp(l / 0.8, 0.0, 1.0);
			float b = clamp((l - 0.7) / 1.5, 0.0, 1.0);
			b = b * b * (3.0 - 2.0 * b);
			vec3 goal = g_tip + g_dir * g_len * (0.04 + 0.92 * fract(INSTANCE_CUSTOM.y * 7.31));
			vec3 rel = w - o;
			vec3 mid = mix(o, goal, 0.45) + vec3(0.0, 110.0, 0.0);
			vec3 c = o + up * (a * a * 14.0 + sin(l * 60.0) * 0.12 * (1.0 - a));
			c = mix(mix(c, mid, b), mix(mid, goal, b), b);
			vec3 fw = normalize(mix(mid - o, goal - mid, b));
			vec3 sd = rel - up * dot(rel, up);
			vec3 dirv = normalize(mix(up, -fw, smoothstep(0.0, 0.35, b)));
			w = c + dirv * VERTEX.y * h * (1.0 + 0.8 * sin(3.1416 * b)) + sd;
			w = mix(w, goal, smoothstep(0.90, 1.0, b));
			hot = max(hot, smoothstep(0.0, 0.5, l));
		}
	}
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(wn, 0.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float near = smoothstep(1.6, 6.5, -VERTEX.z / max(near_k, 0.02));   // 贴着镜头的淡掉
	vec3 n = NORMAL / max(length(NORMAL), 1e-4);
	float fr = pow(1.0 - abs(dot(n, normalize(VIEW))), 1.8);
	float h = cu.w;
	float f1 = texture(nz_b, vec2(UV.x * 1.5 + cu.y * 9.0, yy * h * 0.045 + TIME * 0.22)).r;
	float f2 = texture(nz_b, vec2(cu.y * 5.0 + yy * 0.25, yy * h * 0.02 - TIME * 0.06)).g;
	// 剑柄那头散成丝；落地前整柄更实
	float fray = smoothstep(0.55, 1.05, yy + (f2 - 0.5) * 0.9) * (1.0 - hot);
	float foot = smoothstep(0.0, 0.06, yy);
	float em = clamp((texture(tex, UV).a - 0.157) / 0.843, 0.0, 1.0);
	float vis = (0.45 + 0.55 * cu.z + wake * 0.6) * (1.0 - fray * 0.85);
	float flow = smoothstep(0.50, 0.80, f1);
	vec3 c = deep.rgb * 0.55;
	c += hue.rgb * (0.16 + fr * 0.95 + flow * 0.45 + em * 0.55);
	c += hot_c.rgb * (pow(fr, 3.0) * 0.55 + flow * flow * 0.22 + (hot * 0.55 + wake * 0.35) * (1.0 - yy) * (1.0 - yy));
	c += hue.rgb * hot * 0.55;
	c += hot_c.rgb * exp(-yy * h * 0.9) * 0.6;                    // 扎进地里那一点是亮的
	float a = (0.36 + 0.34 * fr + 0.22 * hot) * vis;
	float g = 1.0;
	if (gone > 0.0) {
		float q = gone * 1.35 - (1.0 - yy) * 0.5 - f1 * 0.5 - cu.y * 0.2;
		g = 1.0 - smoothstep(0.0, 0.12, q);
		c += hot_c.rgb * smoothstep(-0.2, 0.0, q) * 1.2;
	}
	float k = near * g;
	ALBEDO = c * vis * k;
	ALPHA = clamp(a * k, 0.0, 1.0);
}
