// 金刚佛掌「法天象地」的法相 / 金钟罩 / 天降掌的半透青铜（scripts/inherit/fozhang/faxiang.gd、kit_fozhang.gd，2026-11-30）。
// 前面先有一遍只写深度的 fozhang_faxiang_depth（material_override），这一遍是它的 next_pass、render_priority 高一级：
// 只画最靠前的那层面，法相自己的胳膊 / 身子前后叠着不会糊成一团。
// 颜色：边缘一圈亮的青铜光（rim）+ 里头檀紫的内光 + 慢慢往上流的一行行「经文」（按物体局部坐标排的短横，不读贴图、不现算噪声）。
// 手机网页（兼容渲染器）便宜：不读屏幕、不采样贴图、颜色 uniform 都是 source_color。
// near_fade：离镜头这么近（米）就淡掉 —— 法相站在人身后半步、镜头也在人身后，腿和胯会从镜头前擦过去，别糊满屏。
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 bronze : source_color = vec3(0.78, 0.55, 0.32);   // 主色（觉醒换赤金）
uniform vec3 inner : source_color = vec3(0.46, 0.24, 0.44);    // 内光（檀紫）
uniform vec3 rim_col : source_color = vec3(1.0, 0.86, 0.55);   // 边缘光
uniform float alpha = 1.0;          // 整体显隐（升起 / 散去）
uniform float flash = 0.0;          // 出掌那一下亮一下
uniform float body_a = 0.2;         // 身子正对镜头那部分的透明度（越小越虚）
uniform float sutra = 1.0;          // 经文纹的强度
uniform float unit = 1.0;           // 局部坐标 → 米（经文行距按米排；法相是放大 3.5 倍的人，脚本给）
uniform vec2 near_fade = vec2(2.5, 6.5);
uniform vec2 low_fade = vec2(-100.0, -99.0);   // 局部高度（米）低于 x 全透、高过 y 全显：法相只露腰以上（腿不从镜头前擦过）；金钟 / 掌印不用

varying vec3 lp;

void vertex() {
	lp = VERTEX * unit;
}

void fragment() {
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	// 边缘光收窄（只勾轮廓）；正对镜头的面是青铜，往轮廓走慢慢透出檀紫的内光 —— 读得出是一尊有体积的铜像，不是一道道光
	float edge = smoothstep(0.6, 0.97, 1.0 - nv);
	vec3 body = mix(bronze * 0.85, inner * 1.1, smoothstep(0.45, 0.9, 1.0 - nv) * 0.65);
	// 经文：一行行往上流的小方块字（一格一格断开，只在正对镜头的面上：轮廓上拉成长条就成了「一道道金线」）
	float y = lp.y * 2.4 - TIME * 0.25;
	float row = fract(y);
	float band = step(0.14, row) * step(row, 0.36);
	float ang = atan(lp.x, lp.z);
	float cell = ang * 11.0 + floor(y) * 0.61;
	float glyph = step(0.5, fract(cell)) * step(0.3, fract(cell * 2.3 + floor(y) * 1.3));
	float sut = band * glyph * sutra * smoothstep(0.4, 0.7, nv);
	vec3 col = mix(body, rim_col, edge * 0.9);
	col = mix(col, rim_col, sut * 0.6);
	col = mix(col, vec3(1.0, 0.95, 0.85), flash * 0.5);
	ALBEDO = col;
	float a = body_a + edge * 0.5 + sut * 0.2 + flash * 0.25;
	ALPHA = clamp(a, 0.0, 1.0) * alpha * smoothstep(near_fade.x, near_fade.y, length(VERTEX)) * smoothstep(low_fade.x, low_fade.y, lp.y);
}
