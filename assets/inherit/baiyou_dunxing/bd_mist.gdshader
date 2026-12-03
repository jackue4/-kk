// 白幽遁形（2026-12-02）的小件：鬼火芯和雾影描边。全守动漫风（硬边色阶 + 墨圈），烟 / 雾 / 常驻外形另走 bd_toon.gdshader。
// （第一版这里还有半透明的软雾 mode 0 / 雾纱 mode 3 —— 用户 12-02「雾气的效果不好」「统一动漫渲染风」，都换成 bd_toon 了，删掉。）
// mode 1 雾影描边（material_overlay 叠在雾影的网格上）：一道硬边的鬼火轮廓线（外沿磷青、里沿月白），中间几乎透明。
// mode 2 鬼火（面纱 / 雾灵芯 / 雾缕梢 / 魂火 / 眼）：三档硬边 —— 白芯 / 磷青 / 一圈墨。
// 颜色 uniform 都是 source_color：网页兼容渲染器和桌面档一样。near_fade：贴着镜头的部分淡掉。
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 col_lo : source_color = vec3(0.16, 0.14, 0.24);
uniform vec3 col_mid : source_color = vec3(0.78, 0.76, 0.90);
uniform vec3 col_hi : source_color = vec3(0.95, 0.97, 1.0);
uniform vec3 col_acc : source_color = vec3(0.35, 1.0, 0.85);
uniform vec3 col_ink : source_color = vec3(0.05, 0.04, 0.09);
uniform int mode = 2;
uniform float alpha = 1.0;
uniform float flash = 0.0;
uniform float body_a = 0.22;
uniform float unit = 1.0;
uniform vec2 near_fade = vec2(1.2, 3.2);

void fragment() {
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float sil = 1.0 - nv;
	float nf = smoothstep(near_fade.x, near_fade.y, length(VERTEX));
	if (mode == 1) {
		float rim = step(0.7, sil);
		vec3 c = sil > 0.86 ? col_acc : col_hi;
		ALBEDO = mix(c, col_hi, flash * 0.5);
		ALPHA = clamp(0.04 + rim * 0.95 + flash * 0.3, 0.0, 1.0) * alpha * nf;
	} else {
		vec3 c = sil < 0.45 ? col_hi : (sil < 0.8 ? col_acc : col_ink);
		ALBEDO = c;
		ALPHA = alpha * nf;
	}
}
