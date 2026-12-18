// 天幕戏台的天：靛紫的顶 → 玫瑰 → 桃金的地平线；手绘感云带；dawn 0 → 1 = 击败之后的晴朗早晨；mood 1 = 神睁眼（顶上压暗、泛红）
shader_type sky;
uniform sampler2D nz : filter_linear_mipmap, repeat_enable;
uniform vec3 top : source_color = vec3(0.15, 0.13, 0.47);
uniform vec3 mid : source_color = vec3(0.50, 0.32, 0.74);
uniform vec3 low : source_color = vec3(1.0, 0.62, 0.60);
uniform vec3 hor : source_color = vec3(1.0, 0.86, 0.62);
uniform vec3 top2 : source_color = vec3(0.16, 0.50, 0.93);
uniform vec3 mid2 : source_color = vec3(0.40, 0.75, 1.0);
uniform vec3 low2 : source_color = vec3(0.78, 0.94, 1.0);
uniform vec3 hor2 : source_color = vec3(1.0, 0.97, 0.88);
uniform vec3 moodc : source_color = vec3(0.42, 0.04, 0.20);
uniform vec3 cl_lit : source_color = vec3(1.0, 0.82, 0.76);
uniform vec3 cl_shd : source_color = vec3(0.62, 0.42, 0.80);
uniform vec3 cl_lit2 : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cl_shd2 : source_color = vec3(0.74, 0.86, 1.0);
uniform vec3 star : source_color = vec3(1.0, 0.93, 0.72);
uniform float dawn = 0.0;
uniform float mood = 0.0;
uniform vec3 god_dir = vec3(0.0, 0.5, -1.0);
uniform float god_k = 0.0;          // 法相背后的光轮
void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 h = mix(hor, hor2, dawn);
	vec3 col = mix(h, mix(low, low2, dawn), smoothstep(0.0, 0.10, y));
	col = mix(col, mix(mid, mid2, dawn), smoothstep(0.07, 0.30, y));
	col = mix(col, mix(top, top2, dawn), smoothstep(0.26, 0.72, y));
	col = mix(col, moodc * 0.6 + col * 0.45, mood * smoothstep(0.12, 0.6, y));
	// 神那边：一圈圈往外淡开的光轮（硬边两档）+ 放射的丝
	vec3 gd3 = normalize(god_dir);
	float gd = acos(clamp(dot(gd3, d), -1.0, 1.0));
	vec3 gr = normalize(cross(gd3, vec3(0.0, 1.0, 0.0)));
	vec3 gu = cross(gr, gd3);
	float an = atan(dot(d, gr), dot(d, gu));
	float ray = 0.5 + 0.5 * sin(an * 26.0 + TIME * 0.05);
	float halo = (1.0 - smoothstep(0.60, 0.61, gd)) * 0.10 + (1.0 - smoothstep(0.43, 0.44, gd)) * 0.12;
	halo += (1.0 - smoothstep(0.25, 0.95, gd)) * step(0.62, ray) * 0.10;
	col += mix(h, star, 0.5) * halo * god_k * (1.0 - dawn);
	if (y > 0.005) {
		vec2 uv = d.xz / (y + 0.16) * 0.085;
		float n = texture(nz, uv + vec2(TIME * 0.0011, 0.0)).r * 0.65 + texture(nz, uv * 2.6 - vec2(TIME * 0.0017, 0.0)).r * 0.35;
		float band = smoothstep(0.02, 0.10, y) * (1.0 - smoothstep(0.30, 0.62, y));
		float m = smoothstep(0.545, 0.560, n + band * 0.04);
		float sh = smoothstep(0.60, 0.615, n + band * 0.03);
		vec3 cc = mix(mix(cl_shd, cl_shd2, dawn), mix(cl_lit, cl_lit2, dawn), sh);
		col = mix(col, cc, m * band * 0.72);
		// 高处的星（细碎的针尖）
		vec2 su = d.xz / (y + 0.35) * 46.0;
		vec2 id = floor(su);
		float hs = fract(sin(dot(id, vec2(127.1, 311.7))) * 43758.5453);
		float sp = length(fract(su) - 0.5);
		col += star * step(0.965, hs) * (1.0 - smoothstep(0.0, 0.13, sp)) * smoothstep(0.35, 0.6, y) * (1.0 - dawn) * (0.6 + 0.4 * sin(TIME * 2.0 + hs * 900.0));
	}
	COLOR = col;
}
