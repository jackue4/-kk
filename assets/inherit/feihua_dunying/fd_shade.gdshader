// 飞花遁影（2026-12-02）的「花影」系列虚影。第二版按「统一动漫渲染风」：全部实心、硬边色阶 + 描边，不写半透明（灰扑扑的玻璃人不要）；
// 淡出也不是变透明，而是按噪声一块块崩掉（alpha 1 → 0 = 崩的进度），和白幽的烟、飞瀑的水同一路。
// mode 0 花影：墨黑剪影，受光面 / 背光面两档墨色（看得出体积），轮廓一道梨白、最外一丝胭脂（都是硬边）；flash = 出招 / 被换位那一下亮一下。
// mode 1 花茧：一层层鱼鳞似的花瓣（每圈 8 瓣、上下错开半瓣），梨白瓣、瓣根胭脂、瓣边一笔墨，整团慢慢转，外轮廓一道墨。
// mode 2 墨残影（墨影随身）：实心墨色剪影 + 一道胭脂边，按噪声崩掉。
// 颜色都是 source_color：网页兼容渲染器一样。
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 col_ink : source_color = vec3(0.06, 0.05, 0.08);
uniform vec3 col_body : source_color = vec3(0.95, 0.93, 0.9);
uniform vec3 col_acc : source_color = vec3(0.95, 0.35, 0.5);
uniform int mode = 0;
uniform float alpha = 1.0;
uniform float flash = 0.0;
uniform vec2 seed = vec2(0.0);

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float sil = 1.0 - nv;
	float wy = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec2 nq = vec2(lp.x + lp.z * 0.6, lp.y - lp.z * 0.4) * 2.5 + seed;
	float cutn = texture(noise_tex, nq).r;
	if (cutn < 1.0 - alpha) {
		discard;
	}
	vec3 c;
	if (mode == 1) {
		vec2 q = vec2(atan(lp.z, lp.x) * 1.2732 + TIME * 0.12, lp.y * 3.2);
		float row = floor(q.y);
		q.x += 0.5 * mod(row, 2.0);
		vec2 cell = fract(q) - vec2(0.5, 0.0);
		float arc = length(vec2(cell.x * 1.15, cell.y));
		float edge = step(abs(arc - 0.55), 0.06);
		float base = step(arc, 0.32);
		c = wy > -0.2 ? col_body : col_body * 0.82;
		c = base > 0.5 ? col_acc : c;
		c = edge > 0.5 ? col_ink : c;
		c = sil > 0.8 ? col_ink : c;
		c = mix(c, col_body, flash * 0.5);
	} else if (mode == 2) {
		c = sil > 0.72 ? col_acc : col_ink;
	} else {
		c = wy > 0.1 ? col_ink * 1.9 : col_ink;
		c = sil > 0.62 ? col_body : c;
		c = sil > 0.86 ? col_acc : c;
		c = mix(c, col_body, flash * 0.6);
	}
	ALBEDO = c;
}
