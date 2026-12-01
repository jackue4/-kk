// 金刚佛掌的「掌印」（kit_fozhang.gd，2026-11-30 打磨）：一张方片按掌形遮罩（assets/inherit/fozhang/palm_mask.png 的 R 通道，工作者 B 画的）
// 画成一枚青铜掌印 —— 掌里一层半透的铜色 + 往上流的一行行经文短横 + 掌心一枚卍，掌缘一圈亮金，掌外一圈压深的晕（白地面上也勾得出轮廓）。
// 用在：E 飞出去的掌印 / 残影 / 蓄力时手上的掌形 / 打中的掌印溅开 / 天降掌和镇地留在地上的掌印 / 法相掌击。
// 方片的 UV：上 = 指尖；遮罩图的行 = 掌的纵向（上面是腕）→ 采样时 y 翻一下。手机网页便宜：9 次采样一张 256 图、不读屏幕、不现算噪声。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec3 col : source_color = vec3(0.78, 0.55, 0.32);      // 掌里的铜色
uniform vec3 hi : source_color = vec3(1.0, 0.88, 0.58);        // 掌缘 / 卍 / 经文的亮金
uniform vec3 dark : source_color = vec3(0.24, 0.12, 0.08);     // 掌外的暗晕
uniform float alpha = 1.0;
uniform float glow = 0.0;          // 整体提亮（蓄满 / 打中那一下）
uniform float fill = 0.42;         // 掌里的不透明度
uniform float wan = 1.0;           // 卍的强度
uniform float halo = 0.5;          // 掌外暗晕的强度（贴地的掌印小一点）

// 卍：p 在 [-1, 1]，上臂往左拐、左臂往下、下臂往右、右臂往上
float wan_shape(vec2 p) {
	float w = 0.2;
	float a = step(abs(p.x), w) * step(abs(p.y), 1.0);
	a = max(a, step(abs(p.y), w) * step(abs(p.x), 1.0));
	a = max(a, step(abs(p.y - 1.0 + w), w) * step(-1.0, p.x) * step(p.x, 0.0));
	a = max(a, step(abs(p.x + 1.0 - w), w) * step(-1.0, p.y) * step(p.y, 0.0));
	a = max(a, step(abs(p.y + 1.0 - w), w) * step(0.0, p.x) * step(p.x, 1.0));
	a = max(a, step(abs(p.x - 1.0 + w), w) * step(0.0, p.y) * step(p.y, 1.0));
	return a;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float m = texture(mask, uv).r;
	float o = 0.012;
	float er = min(min(texture(mask, uv + vec2(o, 0.0)).r, texture(mask, uv - vec2(o, 0.0)).r),
			min(texture(mask, uv + vec2(0.0, o)).r, texture(mask, uv - vec2(0.0, o)).r));
	float o2 = 0.035;
	float dl = max(max(texture(mask, uv + vec2(o2, 0.0)).r, texture(mask, uv - vec2(o2, 0.0)).r),
			max(texture(mask, uv + vec2(0.0, o2)).r, texture(mask, uv - vec2(0.0, o2)).r));
	float edge = clamp((m - er) * 3.0, 0.0, 1.0);
	float outline = clamp(dl - m, 0.0, 1.0);
	// 经文：掌里一行行往指尖流的短横
	float y = uv.y * 22.0 + TIME * 1.6;
	float row = fract(y);
	float band = step(0.18, row) * step(row, 0.42);
	float g = step(0.42, fract(uv.x * 13.0 + floor(y) * 0.37));
	float sut = band * g * er * 0.55;
	// 掌心的卍（掌心在遮罩的 (0.5, 0.344)）
	float w = wan_shape((uv - vec2(0.5, 0.344)) / 0.085) * er * wan;
	float lit = clamp(edge * 1.2 + w + sut + glow * 0.6, 0.0, 1.0);
	vec3 c = mix(col, hi, lit);
	c = mix(dark, c, smoothstep(0.02, 0.35, m));
	ALBEDO = c;
	float a = m * (fill + edge * 0.5 + w * 0.45 + sut * 0.5 + glow * 0.3);
	a = max(a, outline * halo);
	ALPHA = clamp(a, 0.0, 1.0) * alpha;
}
