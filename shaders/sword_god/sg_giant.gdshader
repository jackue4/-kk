// 万剑合成的那柄巨剑：剑身就是几千柄剑叠出来的 —— 一片片剑鳞。form 从柄往尖长出来；crackk 斩断时从 crack_y 往两头裂、碎掉。
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform vec4 hue : source_color = vec4(1.0, 0.16, 0.22, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.86, 0.72, 1.0);
uniform float form = 1.0;          // 1 = 整柄
uniform float crackk = 0.0;
uniform float heat = 0.0;          // 刚合成：整柄烧得通红发亮，远远就看得见；钉下来以后凉掉
uniform float len = 200.0;
uniform vec3 shade_dir = vec3(0.35, 0.75, -0.45);
varying vec3 lp;
varying vec3 wpos;
varying vec3 wn;
varying float endf;
void vertex() {
	lp = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	endf = step(0.6, abs(NORMAL.y));
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	wn /= max(length(wn), 1e-4);
}
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void fragment() {
	vec2 m = (endf > 0.5 ? lp.xz * vec2(1.0, 1.6) : lp.xy) * len;   // 米；朝剑尖 / 剑柄的面换一个方向铺，不然花纹被拉成竖条
	// 剑鳞：一排排错开的小剑，尖朝剑尖
	vec2 q = vec2(m.x / 1.5, m.y / 7.0);
	float row = floor(q.x);
	q.y += h2(vec2(row, 3.0)) * 1.0;
	vec2 id = vec2(row, floor(q.y));
	vec2 f = fract(q);
	float w = abs(f.x - 0.5) * 2.0;
	float prof = smoothstep(0.0, 0.42, f.y) * (1.0 - smoothstep(0.86, 0.90, f.y) * 0.55);
	float in_ = smoothstep(0.0, 0.10, prof * 0.96 - w);
	float ridge = smoothstep(0.12, 0.0, abs(f.x - 0.5) * 2.0);
	float r = h2(id);
	// 剑身是无数剑影叠出来的：墨紫黑的底、每片鳞只有刃口一线亮，片与片之间透出里面的红光；亮的鳞一阵阵往剑尖淌
	vec3 n0 = wn / max(length(wn), 1e-4);
	float fr = pow(1.0 - clamp(abs(dot(n0, normalize(CAMERA_POSITION_WORLD - wpos))), 0.0, 1.0), 2.0);
	float lit = smoothstep(-0.02, 0.1, dot(n0, normalize(shade_dir)));
	float nw = texture(nz_b, vec2(m.x * 0.020, m.y * 0.006 + TIME * 0.10)).r;
	float wave = smoothstep(0.52, 0.72, nw + (r - 0.5) * 0.22);
	vec3 inkc = mix(vec3(0.010, 0.004, 0.018), vec3(0.030, 0.010, 0.040), r) * (f.x > 0.5 ? 1.35 : 0.8) * mix(0.7, 1.25, lit);
	float rim = in_ * (1.0 - smoothstep(0.10, 0.26, prof * 0.96 - w));
	vec3 steel = inkc + hue.rgb * hue.rgb * (0.03 + wave * 0.26);
	steel += (hue.rgb * 0.55 + hot.rgb * 0.30 * wave) * rim * (0.35 + 0.9 * wave);
	vec3 gap = hue.rgb * (0.30 + 0.75 * wave);
	vec3 col = mix(gap, steel, in_);
	col += (hue.rgb + hot.rgb * 0.4) * ridge * in_ * step(0.80, r) * (0.3 + wave * 0.8);
	col += hue.rgb * pow(fr, 3.0) * 0.18;
	// 剑脊：暗底上一缕缕往剑尖淌的亮丝，不是一整块平涂
	float n1 = texture(nz_b, vec2(m.x * 0.16, m.y * 0.011 + TIME * 0.22)).r;
	float n2 = texture(nz_b, vec2(m.x * 0.34 + 0.3, m.y * 0.023 + TIME * 0.45)).g;
	float vein = smoothstep(0.50, 0.66, n1 * 0.6 + n2 * 0.4);
	float thin = smoothstep(0.035, 0.0, abs(n1 - 0.5)) ;
	vec3 coreC = mix(hue.rgb * 0.16, hue.rgb * 1.15, vein) + hot.rgb * (thin * 0.9 + vein * vein * 0.35);
	col = mix(col, coreC, COLOR.a);
	if (heat > 0.0) {
		float tn = texture(nz_b, vec2(m.x * 0.05, m.y * 0.012 + TIME * 0.6)).r;
		col = mix(col, mix(hue.rgb * 1.25, hot.rgb * 1.5, smoothstep(0.22, 0.58, tn * 0.7 + ridge * 0.3)), heat * 0.85);
	}
	if (form < 1.0) {
		float y = 1.0 - lp.y + (h2(id) - 0.5) * 0.10;
		if (y > form * 1.1) { discard; }
		col = mix(hot.rgb * 1.8, col, smoothstep(0.0, 0.09, form * 1.1 - y));
	}
	if (crackk > 0.0) {
		float n = texture(nz_b, m * 0.02).b;
		float reach = crackk * 1.6 - (1.0 - lp.y);      // 从柄往尖裂
		float e = smoothstep(0.0, 0.5, reach);
		col = mix(col, hot.rgb * 1.8, smoothstep(0.62 - e * 0.35, 0.72 - e * 0.3, n) * step(0.0, reach));
		if (reach > 0.45 + h2(id + 5.0) * 0.5) { discard; }
	}
	ALBEDO = col;
}
