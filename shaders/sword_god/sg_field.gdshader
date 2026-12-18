// 万剑：MultiMesh 里的每一柄都在显卡里自己落、自己升、自己化光（CPU 只写四个数）。模型总高 1、剑尖朝下在 y = 0。
// INSTANCE_CUSTOM：x 第几秒落地（rain 开始起算），y 随机，z 发光深浅，w 高（米）
shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_back, shadows_disabled;

uniform float clk = -1.0;          // 剑雨开始几秒了（< 0 = 一柄都没有）
uniform float lift = -1.0;         // 升空开始几秒了（< 0 = 没升）
uniform float near_k = 1.8;        // 1 = 贴着镜头的剑化开；演出镜头里关掉（不然它脚下那柄看不见）
uniform float gone = 0.0;          // 0 → 1 全部化成光
uniform vec3 g_tip;                // 合成的那柄巨剑：剑尖、朝剑柄的方向、长
uniform vec3 g_dir = vec3(0.0, 1.0, 0.0);
uniform float g_len = 200.0;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 hue : source_color = vec4(0.75, 0.86, 1.0, 1.0);
uniform vec4 body : source_color = vec4(1.0);
uniform vec3 shade_dir = vec3(0.35, 0.75, -0.45);
uniform vec4 shade_tint : source_color = vec4(0.46, 0.46, 0.68, 1.0);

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
	if (clk < 0.0 || s < -2.4) {
		w = o;                                             // 还没轮到：缩成一点
	} else if (s < 0.0) {
		w += up * (-s * 300.0);                            // 直直砸下来，柄那头拖长 = 速度感
		w += up * VERTEX.y * h * 1.6 * smoothstep(0.0, 0.06, -s);
		hot = 1.0;
	} else {
		float q = exp(-s * 5.0);                           // 扎进地里嗡嗡地颤
		w += normalize(MODEL_MATRIX[0].xyz) * sin(s * 42.0) * q * VERTEX.y * h * 0.035;
		hot = exp(-s * 1.6);
	}
	if (lift >= 0.0) {
		float l = lift - INSTANCE_CUSTOM.y * 1.5;
		if (l > 0.0) {
			float a = clamp(l / 0.8, 0.0, 1.0);
			float b = clamp((l - 0.7) / 1.5, 0.0, 1.0);
			b = b * b * (3.0 - 2.0 * b);
			vec3 goal = g_tip + g_dir * g_len * (0.04 + 0.92 * fract(INSTANCE_CUSTOM.y * 7.31));
			vec3 rel = w - o;
			vec3 c = o + up * (a * a * 14.0 + sin(l * 60.0) * 0.12 * (1.0 - a));
			vec3 mid = mix(o, goal, 0.45) + vec3(0.0, 110.0, 0.0);
			c = mix(mix(c, mid, b), mix(mid, goal, b), b);   // 先往上拱再汇进去
			// 飞起来以后剑尖朝前：把局部的「上」转成来向
			vec3 fw = normalize(mix(mid - o, goal - mid, b));
			vec3 ax = normalize(MODEL_MATRIX[0].xyz);
			float yl = VERTEX.y * h;
			vec3 side = rel - up * dot(rel, up);
			vec3 dirv = normalize(mix(up, -fw, smoothstep(0.0, 0.35, b)));
			w = c + dirv * yl * (1.0 + 0.8 * sin(3.1416 * b)) + side;
			w = mix(w, goal, smoothstep(0.90, 1.0, b));
			hot = max(hot, smoothstep(0.0, 0.5, l));
		}
	}
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(wn, 0.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

float h3(vec3 p) {
	return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.5);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// 贴着镜头的剑网点化开，不挡人
	float near = -VERTEX.z;
	if (near < 5.0 * near_k) {
		vec2 g = mod(FRAGCOORD.xy, 4.0);
		float th = fract(dot(floor(g), vec2(0.4375, 0.1875)) + 0.03);
		if (th > smoothstep(1.6, 5.0, near / near_k)) { discard; }
	}
	float g = 0.0;
	if (gone > 0.0) {
		g = gone * 1.3 - (1.0 - yy) * 0.55 - h3(floor(wp * 6.0)) * 0.4 - cu.y * 0.25;
		if (g > 0.0) { discard; }
		g = smoothstep(-0.16, 0.0, g);
	}
	vec3 n = wn / max(length(wn), 1e-4);      // 法线在薄刃上会抵消成 0：直接 normalize 出 NaN，泛光一放大就是一团白
	float lit = smoothstep(0.0, 0.1, dot(n, normalize(shade_dir)));
	vec4 tx = texture(tex, UV);
	float em = clamp((tx.a - 0.157) / 0.843, 0.0, 1.0);      // 图集 alpha 从 40/255 起算 = 发光程度
	vec3 c = tx.rgb * body.rgb * (0.78 + 0.34 * cu.y);
	vec3 col = c * mix(shade_tint.rgb, vec3(1.0), lit);
	col = mix(col, hue.rgb * (0.55 + 0.75 * cu.z + 0.9 * hot), em * (0.35 + 0.65 * max(cu.z, hot)));
	col += hue.rgb * hot * 0.55 * (0.25 + 0.75 * (1.0 - yy));
	col = mix(col, hue.rgb * 2.0, g);
	ALBEDO = col;
}
