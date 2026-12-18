// 从天上垂下来的巨幕：红绒、深褶、金流苏；顶上没进天色里。UV.x 沿幕宽，UV.y 0 顶 → 1 底
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 lit : source_color = vec3(0.86, 0.12, 0.22);
uniform vec3 mid : source_color = vec3(0.64, 0.05, 0.20);
uniform vec3 shd : source_color = vec3(0.36, 0.03, 0.22);
uniform vec3 gold : source_color = vec3(1.0, 0.78, 0.32);
uniform vec3 gold2 : source_color = vec3(0.80, 0.44, 0.22);
uniform vec3 sky : source_color = vec3(0.36, 0.25, 0.66);
uniform float folds = 15.0;
uniform float t = 0.0;
uniform float drop = 1.0;      // 落下来多少（登场）
uniform float gone = 0.0;      // 击败后化掉
uniform sampler2D nz : filter_linear_mipmap, repeat_enable;
varying float v_f;
void vertex() {
	float w = UV.y;
	float ph = UV.x * folds * TAU;
	float sway = sin(t * 0.45 + UV.x * 7.0 + UV.y * 2.2);
	VERTEX += NORMAL * (sin(ph + sway * 0.5) * (2.0 + 3.0 * w) + sway * 4.0 * w);
	VERTEX.y = mix(VERTEX.y + 260.0 * w, VERTEX.y, drop);
	v_f = ph + sway * 0.5;
}
void fragment() {
	float f = sin(v_f + 0.9) * 0.5 + 0.5 + (texture(nz, UV * vec2(5.0, 1.2)).r - 0.5) * 0.30;
	float aa = fwidth(f) + 0.01;
	vec3 c = mix(shd, mid, smoothstep(0.34 - aa, 0.34 + aa, f));
	c = mix(c, lit, smoothstep(0.72 - aa, 0.72 + aa, f));
	float y = UV.y;
	float g = smoothstep(0.930, 0.932, y) * (1.0 - smoothstep(0.945, 0.947, y));
	g = max(g, smoothstep(0.955, 0.957, y));
	float tas = fract(UV.x * folds * 9.0);
	if (y > 0.965 && abs(tas - 0.5) > 0.5 - (y - 0.965) * 9.0) {
		discard;
	}
	float dam = abs(fract(UV.x * folds * 0.5) - 0.5) * 2.0 + abs(fract(y * 11.0) - 0.5) * 2.0;
	c = mix(c, mix(c, gold2, 0.5), (1.0 - smoothstep(0.26, 0.30, abs(dam - 0.62))) * 0.35);
	c = mix(c, mix(gold2, gold, step(0.45, f)), g);
	c = mix(c, sky, 1.0 - smoothstep(0.02, 0.42, y));
	float nn = texture(nz, UV * vec2(3.0, 2.0)).r;
	if (nn < gone * 1.2 || nn * 0.5 + y * 6.0 < 0.5) {
		discard;
	}
	ALBEDO = mix(c, gold, (1.0 - smoothstep(gone * 1.2, gone * 1.2 + 0.05, nn)) * step(0.001, gone));
}
