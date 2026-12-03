// 熔岩崩拳的「熔岩虚影」（2026-12-02 用户：「不要用实体建模，都用虚影」）：巨拳 / 地涌巨拳 / 火山都用它，不再是实心的玄武岩块。
// 照佛掌法相的做法（fozhang_faxiang）：前面一遍 rb_ghost_depth 只写深度（material_override），这一遍是它的 next_pass、render_priority 高一级，
// 只画最靠前的一层面 —— 半透明的块自己前后叠着不会糊成一团。
// 样子：正对镜头的面是一层很淡的暗赤（看得见后面，是「虚」的）；往轮廓走先压一圈暗边（白格子地上靠它读形状），最外一圈烧亮；
// 身上一道道熔岩脉顺着 flow_dir 往后流（cine_noise 的等值线，不现算噪声）。flash = 出手 / 落地那一下整体亮一下。
// 颜色 uniform 都是 source_color：网页兼容渲染器和桌面档一样。near_fade：贴着镜头的部分淡掉（大件从镜头前擦过不糊屏）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 col_hot : source_color = vec3(1.0, 0.86, 0.5);
uniform vec3 col_lava : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 col_deep : source_color = vec3(0.55, 0.07, 0.02);
uniform vec3 col_ink : source_color = vec3(0.08, 0.015, 0.0);
uniform float alpha = 1.0;
uniform float flash = 0.0;
uniform float body_a = 0.2;          // 正对镜头那部分多实（越小越虚）
uniform float unit = 1.0;            // 局部坐标 → 米（熔脉的疏密按米算；脚本按缩放给）
uniform vec2 flow_dir = vec2(0.0, 1.0);
uniform vec2 near_fade = vec2(2.0, 5.0);

varying vec3 lp;

void vertex() {
	lp = VERTEX * unit;
}

void fragment() {
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float sil = 1.0 - nv;
	vec2 q = vec2(lp.x + lp.z * 0.6, lp.y + lp.z * 0.45) * 0.3;
	float n = texture(noise_tex, q + flow_dir * TIME * 0.3).r;
	float n2 = texture(noise_tex, q * 2.1 - flow_dir * TIME * 0.45).b;
	float face = smoothstep(0.25, 0.7, nv);
	float vein = (1.0 - smoothstep(0.0, 0.05, abs(n - 0.5))) * face;
	// 身子：饱和的暗赤（半透明叠在白地上不发粉：底色要深、要够实）
	vec3 body = mix(col_deep, col_lava, smoothstep(0.35, 0.85, n2) * 0.4);
	float dark = smoothstep(0.35, 0.6, sil) * (1.0 - smoothstep(0.75, 0.9, sil));
	vec3 col = mix(body, col_ink, dark * 0.75);
	float rim = smoothstep(0.78, 0.96, sil);
	vec3 glow = mix(col_lava, col_hot, 0.45);
	col = mix(col, glow, rim);
	col = mix(col, mix(col_lava, col_hot, vein * vein), vein);
	col = mix(col, glow, flash * 0.6);
	ALBEDO = col;
	float a = body_a + dark * 0.5 + rim * 0.7 + vein * 0.45 + flash * 0.25;
	ALPHA = clamp(a, 0.0, 1.0) * alpha * smoothstep(near_fade.x, near_fade.y, length(VERTEX));
}
