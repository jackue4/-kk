// 超能飞行 · 起飞蹬地 / 落地砸地的冲击波（2026-12-14 FL-02，scripts/flight/fl_impact_fx.gd）。
// 同一个着色器画两种圈（网格不同，UV 约定一样：UV.x 绕一圈，UV.y = 0 根 → 1 梢）：
//   · 尘浪：一圈立起来的墙（根贴地、梢朝上往外翻），梢被噪声咬成一条条尖舌 —— 镜头在人身后偏低的位置，平贴地面的环被压成一条线，立起来的才看得见；
//   · 贴地冲击环：根在外沿（最亮的一道硬边往外推），梢朝里，被撕成一截一截。
// fade 0 → 1：刚炸开是整圈实心，往后从梢开始一截截碎掉，最后只剩根上几块再没掉。
// 四段硬色阶（白芯 → 焰色 → 焰身 → 墨边），alpha 硬切，不半透明；不读屏幕、不现算噪声（cine_noise：R / B = fbm，四方连续）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 col_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 col_flame : source_color = vec4(0.9, 0.86, 0.78, 1.0);
uniform vec4 col_body : source_color = vec4(0.7, 0.66, 0.6, 1.0);
uniform vec4 col_ink : source_color = vec4(0.3, 0.27, 0.26, 1.0);
uniform float fade = 0.0;
uniform float jag = 0.6;         // 梢撕得多碎（0 = 齐整一圈，1 = 全是尖舌）
uniform float seed = 0.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	// 绕一圈用整数倍频：接缝处连续
	float n1 = texture(noise_tex, vec2(u * 3.0 + seed, seed * 0.71 + fade * 0.3)).r;
	float n2 = texture(noise_tex, vec2(u * 8.0 - seed * 1.3, v * 0.7 - fade * 0.9)).b;
	float top = (1.0 - jag) + jag * smoothstep(0.25, 0.75, n1);      // 这个方向上的舌头有多高
	float dens = top - v;
	dens += (n2 - 0.5) * (0.25 + 0.55 * fade);                        // 越往后被咬得越碎
	dens -= fade * fade * 1.15;                                       // 从梢往根散掉
	float m = step(0.0, dens);
	float h = clamp(dens / 0.62, 0.0, 1.0);
	vec3 col = col_ink.rgb;
	col = mix(col, col_body.rgb, step(0.1, h));
	col = mix(col, col_flame.rgb, step(0.36, h));
	col = mix(col, col_core.rgb, step(0.68, h));
	ALBEDO = col;
	ALPHA = m;
}
