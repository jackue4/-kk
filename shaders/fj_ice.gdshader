// 法诀 · 玄冰（冰锥本体 / 冰刺 / 碎冰 / 冻住的冰壳都用这一个）。
// 切面晶体：每个面一个平法线，面心深、棱线亮（UV 当重心坐标用），里面几道假的折射暗纹跟着视角滑。
// 不透明 + 抖动淡出；墨线走 next_pass。
// UV：三角面的重心坐标前两项，UV2.x：第三项（四边面的对角线那一项恒为 1，不当棱画）；UV2.y：0 根 … 1 尖；COLOR.r：每个面一个随机数。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 col_edge : source_color = vec4(0.94, 1.0, 1.0, 1.0);
uniform vec4 col_body : source_color = vec4(0.36, 0.84, 1.0, 1.0);
uniform vec4 col_deep : source_color = vec4(0.03, 0.12, 0.36, 1.0);
uniform float glow = 0.0;
uniform float fade = 1.0;
uniform float seed = 0.0;
uniform float frost = 0.0;     // 冰壳用：面心发一点白雾
uniform float clear = 0.0;     // 冰壳用：面心按这个比例镂空（看得见里面冻着的人），棱线和轮廓边留实

float bayer4(vec2 p) {
	return fract(52.9829189 * fract(dot(floor(p), vec2(0.06711056, 0.00583715))));
}

void fragment() {
	if (fade < 0.999 && fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 bc = vec3(UV.x, UV.y, UV2.x);
	float ed = min(bc.x, min(bc.y, bc.z));
	float w = max(fwidth(ed) * 1.6, 0.02);
	float line = 1.0 - smoothstep(0.012, 0.012 + w, ed);

	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	float lit = clamp(dot(n, normalize(vec3(0.25, 0.8, 0.55))) * 0.5 + 0.5, 0.0, 1.0);
	float rim = pow(1.0 - clamp(abs(n.z), 0.0, 1.0), 1.6);
	float tip = UV2.y;
	float face = COLOR.r;

	// 假折射：几道暗纹随法线 / 视角滑动，每个面错开一点
	float band = sin((n.x * 2.7 + n.y * 3.9 + tip * 5.0 + face * 6.2831 + seed) * 2.4);
	band = smoothstep(0.2, 0.9, band);

	float shade = 0.12 + 0.7 * lit * lit + face * 0.16;
	vec3 c = mix(col_deep.rgb, col_body.rgb, clamp(shade, 0.0, 1.0));
	c = mix(c, col_deep.rgb * 1.6, band * 0.35 * (1.0 - lit));
	c += col_body.rgb * rim * 0.55;
	c = mix(c, col_edge.rgb, clamp(line + pow(tip, 3.0) * 0.5 + rim * rim * 0.35, 0.0, 1.0));
	c = mix(c, mix(col_edge.rgb, col_body.rgb, 0.45), frost * (0.2 + 0.25 * lit) * (1.0 - line));
	if (clear > 0.0) {
		float keep = max(max(line, rim * 1.3), band * 0.5);
		if (keep < 0.55 && bayer4(FRAGCOORD.xy + vec2(7.0, 3.0)) < clear) {
			discard;
		}
	}
	c = mix(c, col_edge.rgb * 1.2, clamp(glow, 0.0, 1.0) * 0.8);
	ALBEDO = c;
}
