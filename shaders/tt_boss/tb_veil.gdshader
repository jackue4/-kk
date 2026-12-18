// TB-01 三阶「瞑夜」场景四周的流光：围着整片城区的一圈大幕（一个没盖的圆筒，从里面看），上面是往天上流的光带，像极光也像被黑洞吸上去的光。
// 加色、很淡、软边（和黑洞同一路数，不走硬边）；下沿收在楼后面、上沿淡进天里。UV.x = 绕一圈，UV.y = 0 顶 … 1 底。
// k = 出现了多少；power = 蓄归墟时更亮；toward = 黑洞在一圈里的哪个方位（0 ~ 1），朝那边的光带更密、往那边斜。
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 c_low : source_color = vec4(0.30, 0.62, 1.0, 1.0);
uniform vec4 c_high : source_color = vec4(0.50, 0.32, 0.95, 1.0);
uniform float k = 1.0;
uniform float power = 1.0;
uniform float t = 0.0;
uniform float toward = 0.0;

float sq_(float v) {
	return v * v;
}

void fragment() {
	float u = UV.x;
	float h = 1.0 - UV.y;                                           // 0 底 … 1 顶
	// 离黑洞方位多远（绕圈，-0.5 ~ 0.5）；越往上越朝黑洞那边斜（被吸过去）
	float du = fract(u - toward + 0.5) - 0.5;
	float uu = u - du * h * 0.30;
	// 帘子：三道，下沿各自起伏、慢慢飘（低频噪声定「这一段有没有帘子」和下沿多高）
	vec3 col = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float e = textureLod(noise_tex, vec2(uu * (2.0 + fi) + fi * 0.37 + t * 0.003 * (fi - 1.0), 0.31 * fi + t * 0.004), 1.0).r;
		float foot = 0.10 + 0.16 * fi + 0.22 * e;                     // 这一道帘子的下沿在多高
		float y = (h - foot) / (0.34 + 0.10 * fi);                    // 0 下沿 … 1 帘子顶
		if (y > 0.0 && y < 1.0) {
			// 细丝：横向很密、竖向几乎不变（一根根往上拉的光丝），慢慢横移 + 往上流
			float ray = textureLod(noise_tex, vec2(uu * (38.0 + 17.0 * fi) + 0.02 * sin(h * 9.0 + t * 0.3 + fi), h * 0.10 - t * (0.012 + 0.004 * fi)), 0.0).g;
			float ray2 = textureLod(noise_tex, vec2(uu * (90.0 + 30.0 * fi) + fi, h * 0.22 - t * 0.02), 0.0).b;
			float rays = 0.35 + 0.9 * smoothstep(0.30, 0.85, ray) + 0.35 * ray2;
			// 竖向：下沿最亮、一条亮边，往上慢慢淡
			float prof = smoothstep(0.0, 0.10, y) * exp(-y * 2.6) + 0.35 * exp(-sq_((y - 0.06) / 0.05));
			float env = smoothstep(0.38, 0.70, e);
			vec3 c = mix(c_low.rgb, c_high.rgb, clamp(y * 1.3 + fi * 0.18, 0.0, 1.0));
			col += c * prof * rays * env * (0.75 - 0.15 * fi);
		}
	}
	float fade = smoothstep(0.03, 0.14, h) * smoothstep(1.0, 0.7, h);
	float side = mix(0.6, 1.3, smoothstep(0.5, 0.0, abs(du)));
	ALBEDO = col * fade * side * k * power * 0.42;
}
