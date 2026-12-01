shader_type canvas_item;
// 图鉴古卷 · 成片（scripts/inherit/codex_book.gd）：背景的星空在这儿画，3D 小视口拍的书（透明底，颜色是预乘过透明度的）叠在上面。
// 2026-11-30 第三轮（用户：「不需要书桌背景，参考抽卡页面，在一个类似宇宙空间的地方即可」）：书案拿掉了，书悬在星空里。
//   星空 = 深靛的底（书背后一团蓝紫的亮）+ 一道左下到右上的银河（噪声咬边、带里有暗的尘埃）+ 左上一颗暖色的亮星和它的星云（照着书的那片暖光从这儿来）
//          + 右下一抹青 + 两层星点（各自闪）。噪声 / 星点都查贴图（fx/cine/cine_noise.png、assets/inherit/draw3d/stars.png），不现算（手机上铺满屏）。
//   scene_k  书显出来多少（载入时 0 = 只有星空，搭好了淡进来）
//   vig 暗角    focus 把玩一张卡时：后面压暗、虚开（blur > 0 才多取几次；手机档只压暗）
// 不闪屏、不做全屏滤镜。

uniform sampler2D scene_tex : filter_linear, repeat_disable;
uniform sampler2D star_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float aspect = 1.78;
uniform float vig = 0.42;
uniform float focus = 0.0;
uniform float blur = 0.0;
uniform float scene_k = 1.0;
uniform vec2 px = vec2(0.001, 0.001);

vec3 space(vec2 uv) {
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
	float tm = TIME;
	// 底：四角沉进深靛，书背后托着一团蓝紫的亮
	float r = length(p * vec2(0.72, 1.0));
	vec3 c = mix(vec3(0.105, 0.09, 0.25), vec3(0.016, 0.018, 0.055), smoothstep(0.0, 0.92, r));
	// 银河：q.x 沿着带子（左下 → 右上）、q.y 垂直带子
	vec2 q = vec2(p.x * 0.819 - p.y * 0.574, p.x * 0.574 + p.y * 0.819);
	float n1 = texture(noise_tex, q * vec2(0.33, 0.66) + vec2(tm * 0.004, 0.13)).r;
	float n2 = texture(noise_tex, q * vec2(0.9, 1.7) + vec2(-tm * 0.006, 0.57)).b;
	float by = (q.y + 0.1 + (n1 - 0.5) * 0.24) / 0.21;
	float band = exp(-by * by);
	float lane = smoothstep(0.42, 0.72, n2);
	c += mix(vec3(0.3, 0.27, 0.6), vec3(0.8, 0.72, 0.95), n1) * band * (0.16 + 0.3 * n1) * (1.0 - 0.62 * lane);
	// 左上：一颗暖色的亮星 + 它周围的星云
	vec2 w1 = p - vec2(-0.2 * aspect, -0.45);      // 顶上偏左、书的上沿外面（别压着左上角的返回钮和「已集」）
	float d1 = dot(w1, w1);
	c += vec3(1.0, 0.7, 0.4) * exp(-d1 * 2.4) * (0.16 + 0.24 * n2);
	c += vec3(1.0, 0.9, 0.74) * (exp(-d1 * 90.0) * 0.7 + exp(-d1 * 900.0) * 0.9);
	// 右下：一抹青
	vec2 w2 = p - vec2(0.5 * aspect - 0.22, 0.42);
	c += vec3(0.16, 0.46, 0.6) * exp(-dot(w2, w2) * 2.8) * (0.08 + 0.2 * n1);
	// 星：小星一层、大星一层（R 小星 / B 大星 / G 这颗星的闪烁相位）
	vec4 s1 = texture(star_tex, p * 1.15 + vec2(0.11, 0.37));
	vec4 s2 = texture(star_tex, p * 0.62 + vec2(0.53 + tm * 0.0012, 0.21));
	float tw1 = 0.7 + 0.3 * sin(tm * 1.7 + s1.g * 6.2831853);
	float tw2 = 0.65 + 0.35 * sin(tm * 1.1 + s2.g * 6.2831853);
	c += vec3(0.85, 0.9, 1.0) * s1.r * tw1 * 0.8;
	c += vec3(1.0, 0.95, 0.88) * (s2.b * 1.15 + s2.r * 0.45) * tw2 * (0.6 + 0.9 * band);
	return c;
}

void fragment() {
	vec4 s;
	if (blur > 0.01) {
		vec2 r = px * blur;
		s = texture(scene_tex, UV) * 0.2;
		s += texture(scene_tex, UV + r * vec2(1.0, 0.25)) * 0.1;
		s += texture(scene_tex, UV + r * vec2(-1.0, -0.25)) * 0.1;
		s += texture(scene_tex, UV + r * vec2(0.25, -1.0)) * 0.1;
		s += texture(scene_tex, UV + r * vec2(-0.25, 1.0)) * 0.1;
		s += texture(scene_tex, UV + r * vec2(0.72, 0.72)) * 0.1;
		s += texture(scene_tex, UV + r * vec2(-0.72, -0.72)) * 0.1;
		s += texture(scene_tex, UV + r * vec2(0.72, -0.72)) * 0.1;
		s += texture(scene_tex, UV + r * vec2(-0.72, 0.72)) * 0.1;
	} else {
		s = texture(scene_tex, UV);
	}
	vec3 c = space(UV) * (1.0 - s.a * scene_k) + s.rgb * scene_k;
	// 把玩时：后面压暗、偏冷一点
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, mix(vec3(lum), c, 0.7) * vec3(0.3, 0.3, 0.36), focus);
	float vd = length((UV - 0.5) * vec2(1.0, 0.9)) * 1.5;
	c *= 1.0 - vig * smoothstep(0.42, 1.18, vd);
	COLOR = vec4(c, 1.0);
}
