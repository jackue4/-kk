// PH-01 手机打开时的背景虚化 · 手机 / 网页档（gl_compatibility，scripts/phone/ph_blur.gd）。
// 不读屏幕：场景另用一台小镜头渲到 1/6 大小的子视口（src），这里双线性放大 + 3×3 高斯再糊一层，压暗、去点饱和、加暗角，
// 按 amt 盖到清楚的画面上（amt = 1 时整屏不透明，主视口的 3D 就关掉不画）。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D src : filter_linear, repeat_disable;
uniform vec2 px = vec2(0.004, 0.008);     // src 一个像素在 UV 里多大
uniform float amt = 0.0;

void fragment() {
	vec2 d = UV - 0.5;
	float vig = smoothstep(0.25, 0.85, length(d * vec2(1.0, 0.8)) * 1.3);
	vec2 o = px * 1.25;
	vec3 c = texture(src, UV).rgb * 4.0;
	c += (texture(src, UV + vec2(o.x, 0.0)).rgb + texture(src, UV - vec2(o.x, 0.0)).rgb
		+ texture(src, UV + vec2(0.0, o.y)).rgb + texture(src, UV - vec2(0.0, o.y)).rgb) * 2.0;
	c += texture(src, UV + o).rgb + texture(src, UV - o).rgb
		+ texture(src, UV + vec2(o.x, -o.y)).rgb + texture(src, UV + vec2(-o.x, o.y)).rgb;
	c /= 16.0;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), 0.22);
	c *= 1.0 - (0.22 + vig * 0.3);
	c = mix(c, vec3(0.05, 0.06, 0.1), 0.08);
	COLOR = vec4(c, amt);
}
