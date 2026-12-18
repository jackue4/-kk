shader_type spatial;
// 拾取光团 / 起飞和入体那一下的收光（scripts/loot_orb.gd；2026-12-14 负责人：「掉落物拾取后也有个光效，这个也要同步优化一下」）。
// 原来是 vfx_sprite 的几张线条面片（两道线圈 + 十字星 + 针形拖尾）；现在和掉落物的光柱 / 法阵圈一套画法、一套四档颜色。
// 一张正对镜头的面片（节点缩放 = 直径，米）：
//   mode 0 光团：针尖大的近白芯 + 被转着的丝絮搅着的品阶色内光 + 很淡的深色外晕；
//           绕着芯转的一两道倾斜的细轨道环（转到前面亮、背面暗，环上一颗亮珠）；四道很细的星芒；
//   mode 1 收光：k 0 → 1 一道发丝细环撑开（inward = 1 时反过来往里收），环后面拖着被噪声咬断的放射细丝，
//           中间一团很快淡掉的柔光（尺寸有上限，不闪屏）。
// pull：整片往镜头拉近多少米（入体那一下在胸口：不拉会被身子挡掉大半）。预乘混合，细线按一个像素兜底。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D nz_b : filter_linear_mipmap, repeat_enable;
uniform vec4 c_core : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform vec4 c_hot : source_color = vec4(1.0, 0.9, 0.6, 1.0);
uniform vec4 c_body : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform vec4 c_deep : source_color = vec4(0.95, 0.5, 0.12, 1.0);
uniform float mode = 0.0;
uniform float power = 1.0;
uniform float k = 1.0;             // 光团：0 → 1 张开；收光：进度
uniform float rings = 1.0;         // 光团的轨道环几道（1 / 2）
uniform float inward = 0.0;        // 收光：1 = 往里收（入体）
uniform float seed = 0.0;
uniform float pull = 0.0;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	vec4 vc = VIEW_MATRIX * vec4(org, 1.0);
	float dist = length(vc.xyz);
	vc.xyz -= normalize(vc.xyz) * min(pull, dist * 0.5);
	VERTEX = vc.xyz + vec3(VERTEX.xy * sc, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

float lo_line(float d, float w) {
	float q = d / w;
	return exp(-q * q);
}

vec2 lo_rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// 一道倾斜的轨道环：tilt 朝向，squash 压扁多少，rad 半径；转到前面亮，环上一颗亮珠
float lo_orbit(vec2 p, float tilt, float squash, float rad, float spin_t, float px) {
	vec2 q = lo_rot(p, tilt);
	vec2 e = vec2(q.x, q.y / squash);
	float er = length(e);
	float ang = atan(e.y, e.x);
	float w = max(0.011, px * 0.75);
	// 压扁以后沿短轴方向的距离要折回来，线才是等粗的
	float d = abs(er - rad) * mix(squash, 1.0, abs(cos(ang)));
	float front = 0.35 + 0.65 * (0.5 + 0.5 * sin(ang));
	float bq = (mod(ang - spin_t + PI, TAU) - PI) / 0.5;
	float bead = exp(-bq * bq);
	return lo_line(d, w) * (front * 0.75 + bead * 1.1) * (0.011 / w * 0.5 + 0.5);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = TIME;
	float px = fwidth(r) + 1e-5;
	vec3 col;
	float occ;
	if (mode < 0.5) {
		float open = clamp(k, 0.0, 1.0);
		float swirl = texture(nz_a, lo_rot(p, t * 1.6 + seed) * 0.55 + 0.5 + seed).b;
		float core = lo_line(r, max(0.055, px));
		float inner = lo_line(r, 0.2) * (0.55 + 0.9 * swirl);
		float q0 = r / 0.36;
		float halo = 1.0 / (1.0 + q0 * q0);
		halo *= halo * smoothstep(1.0, 0.55, r);
		// 星芒：四道细线，慢慢转
		vec2 sp = lo_rot(p, 0.5 + 0.25 * sin(t * 1.3 + seed));
		float ws = max(0.012, px * 0.8);
		float spike = max(lo_line(sp.y, ws) * exp(-abs(sp.x) * 3.6), lo_line(sp.x, ws) * exp(-abs(sp.y) * 5.0)) * smoothstep(1.0, 0.7, r);
		float orb = lo_orbit(p, 0.5 + seed, 0.36, 0.46 * open, t * 7.0 + seed, px);
		if (rings > 1.5) {
			orb += lo_orbit(p, -0.75 + seed, 0.28, 0.58 * open, -t * 5.5 + seed * 2.0, px) * 0.8;
		}
		col = c_deep.rgb * halo * 0.32
				+ c_body.rgb * inner * 0.85
				+ c_hot.rgb * (orb * 0.9 + spike * 0.5 + core * 0.4)
				+ c_core.rgb * core * 0.85;
		occ = clamp(core * 0.8 + inner * 0.45 + orb * 0.3, 0.0, 0.85);
		float kk = power * (0.4 + 0.6 * open);
		col *= kk;
		occ *= kk;
	} else {
		float u = clamp(k, 0.0, 1.0);
		float e = 1.0 - (1.0 - u) * (1.0 - u);
		float rr = mix(mix(0.12, 0.86, e), mix(0.86, 0.1, u * u), inward);
		float fade = (1.0 - u) * (1.0 - u);
		float w = max(0.012, px * 0.75);
		float ring = lo_line(r - rr, w);
		float a = atan(p.y, p.x);
		// 环后面拖着的放射细丝（撑开时在环里面，往里收时在环外面）
		float back = mix(rr - r, r - rr, inward);
		float trail_m = smoothstep(0.0, 0.03, back) * exp(-back * 10.0);
		float ray = textureLod(nz_b, vec2(r * 0.7 + seed, a / TAU * 3.0 + seed), 0.0).r;
		float rays = ray * ray * ray * trail_m * 1.8;
		float glowr = lo_line(r - rr, 0.07);
		float flash = lo_line(r, 0.3) * mix(1.0 - u, u, inward);
		flash *= flash;
		col = c_deep.rgb * glowr * 0.3
				+ c_body.rgb * (rays * 0.7 + glowr * 0.3 + flash * 0.55)
				+ c_hot.rgb * (ring * 0.85 + rays * 0.3)
				+ c_core.rgb * (ring * 0.3 + flash * 0.35);
		occ = clamp(ring * 0.5 + flash * 0.3, 0.0, 0.7);
		float kk2 = power * mix(fade, smoothstep(0.0, 0.2, u) * (1.0 - u * u * u), inward) * smoothstep(1.0, 0.92, r);
		col *= kk2;
		occ *= kk2;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	col *= 1.12;
#endif
	ALBEDO = col;
	ALPHA = clamp(occ, 0.0, 0.9);
}
