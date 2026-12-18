// 剑：贴图（assets/sword_god/swords.png 图集），a = 发光程度。form 0 → 1 从柄往尖长出来；glow 整体亮度；hue 给神剑的发光染色。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 hue : source_color = vec4(1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform float glow = 1.0;
uniform float form = 1.0;
uniform float y_lo = -0.6;
uniform float y_hi = 2.6;
uniform vec4 edge_col : source_color = vec4(1.0, 0.9, 0.8, 1.0);
uniform float charge = 0.0;       // 剑身上往尖流的亮纹（蓄招）
uniform float crackk = 0.0;       // 快碎了
uniform vec3 shade_dir = vec3(0.35, 0.75, -0.45);

uniform float zk = 1.0;
varying vec3 wn;
varying vec3 lp;

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5);
}

void vertex() {
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	lp = VERTEX;
	// 深度往镜头这边挪：裂缝（和正从里面出来的剑）切在整座城前面，不被楼挡住
	if (zk < 0.999) {
		vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		POSITION = PROJECTION_MATRIX * vp;
		vec4 q = PROJECTION_MATRIX * vec4(vp.xyz * zk, 1.0);
		POSITION.z = q.z / q.w * POSITION.w;
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	vec4 tx = texture(tex, UV);
	float em = clamp((tx.a - 0.157) / 0.843, 0.0, 1.0);      // 图集 alpha 从 40/255 起算 = 发光程度
	vec3 c = tx.rgb * tint.rgb;
	vec3 n = wn / max(length(wn), 1e-4);      // 法线在薄刃上会抵消成 0：直接 normalize 出 NaN，泛光一放大就是一团白
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	if (dot(n, v) < 0.0) {
		n = -n;
	}
	float lit = smoothstep(0.0, 0.1, dot(n, normalize(shade_dir)));
	float sp = smoothstep(0.90, 0.97, dot(reflect(-v, n), normalize(shade_dir)));
	vec3 col = c * mix(vec3(0.55, 0.52, 0.72), vec3(1.0), lit) + vec3(0.5) * sp * (1.0 - em);
	vec3 g = c * hue.rgb;
	float puls = 0.85 + 0.15 * sin(TIME * 5.0 + lp.y * 6.0);
	float run = charge * smoothstep(0.75, 1.0, sin(lp.y * 5.0 - TIME * 22.0) * 0.5 + 0.5);
	col = mix(col, g * (1.15 + glow * 0.6 * puls) + vec3(run * 0.6), em);
	col += hue.rgb * run * 0.25 + edge_col.rgb * charge * 0.12;
	if (crackk > 0.0) {
		float k = h2(floor(lp.xy * 9.0));
		col = mix(col, edge_col.rgb * 1.6, step(1.0 - crackk * 0.55, k));
	}
	if (form < 1.0) {
		float y = (lp.y - y_lo) / (y_hi - y_lo) + (h2(floor(lp.xy * 16.0)) - 0.5) * 0.12;
		if (y > form) {
			discard;
		}
		col = mix(edge_col.rgb * 2.0, col, smoothstep(0.0, 0.12, form - y));
	}
	ALBEDO = col;
}
