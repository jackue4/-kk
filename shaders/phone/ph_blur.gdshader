// PH-01 手机打开时的背景虚化 · 电脑档（Forward+，scripts/phone/ph_blur.gd）。
// 用户 2026-12-17「打开系统手机的时候，游戏背景虚化一点，让玩家聚焦手机界面」。
// 读整屏画面，按 amt 取更糊的 mip（屏幕纹理的 mip 是高斯糊过的），再压暗、去点饱和、加暗角。
// 手机 / 网页档不用这份（规范：手机档不读 SCREEN_TEXTURE），用 ph_blur_vp.gdshader。
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap;
uniform float amt = 0.0;

void fragment() {
	vec2 d = UV - 0.5;
	float vig = smoothstep(0.25, 0.85, length(d * vec2(1.0, 0.8)) * 1.3);
	vec3 c = textureLod(scr, SCREEN_UV, amt * 2.7).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), 0.22 * amt);
	c *= 1.0 - (0.22 + vig * 0.3) * amt;
	c = mix(c, vec3(0.05, 0.06, 0.1), 0.08 * amt);
	COLOR = vec4(c, 1.0);
}
