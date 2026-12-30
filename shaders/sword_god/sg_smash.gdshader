// 飞弹打中主角那一下（2026-12-22 照负责人给的图）：中间一团白热的光（来的那一侧偏橙粉），往外炸开一把半透明的冰蓝晶片，
// 能量丝穿过去继续往后卷，几片橙色小方框和一道道蓝色短光线顺着飞弹的方向甩出去。一个网格、一次绘制。
// 晶片是有棱面、有亮边的半透明晶体（不是实心三角尖刺），炸开后很快从尖上往回溶掉。
// 网格（局部坐标 +Y = 飞弹飞的方向）：COLOR.rgb = 往哪边去（×2 − 1），COLOR.a = 随机；UV = 面上的位置；UV2 = (哪一种, 长 / 速度)
//   0 晶片：VERTEX.x / z 横向、y 沿长 0~1；1 能量丝：VERTEX = (沿长, 横向 ±1, 相位)；2 方框、3 光线：VERTEX.xy = ±1；4 亮核
shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D nz_a : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
uniform float life = 0.6;
uniform vec4 col : source_color = vec4(0.22, 0.66, 1.0, 1.0);
varying float kind;
varying float rnd;
varying float fade;
varying float facet;
varying vec2 pq;
void vertex() {
	kind = floor(UV2.x + 0.5);
	rnd = COLOR.a;
	pq = UV;
	facet = 0.5;
	vec3 o = MODEL_MATRIX[3].xyz;
	float S = length(MODEL_MATRIX[0].xyz);
	mat3 B = mat3(MODEL_MATRIX) / S;
	vec3 ax = normalize(B * (COLOR.rgb * 2.0 - 1.0));
	vec3 d = B[1];
	vec3 view = normalize(CAMERA_POSITION_WORLD - o);
	float u = clamp(t / life, 0.0, 1.0);
	float burst = 1.0 - exp(-t * 30.0);
	float len = UV2.y;
	vec3 c = o;
	if (kind < 0.5) {
		vec3 x = normalize(cross(ax, abs(ax.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 z = cross(x, ax);
		float w = 1.0 - 0.6 * smoothstep(0.35, 1.0, u);
		c += (ax * (0.10 + VERTEX.y * len * burst + 0.35 * u * len) + (x * VERTEX.x + z * VERTEX.z) * len * w) * S;
		vec3 n = normalize(x * NORMAL.x + z * NORMAL.z + ax * NORMAL.y);
		facet = abs(dot(n, view));
		fade = 1.0;
	} else if (kind < 1.5) {
		float e = VERTEX.x;
		float ph = VERTEX.z + e * 2.6 + t * 3.0;
		vec3 x = normalize(cross(d, abs(d.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 z = cross(x, d);
		float reach = len * (0.35 + 0.65 * (1.0 - exp(-t * 12.0)));
		float r1 = 0.10 + 1.15 * e * e;
		vec3 rad = x * cos(ph) + z * sin(ph);
		vec3 tan_ = normalize(d * reach + rad * 2.3 * e + (z * cos(ph) - x * sin(ph)) * r1 * 2.6);
		vec3 sd = cross(tan_, view);
		sd /= max(length(sd), 1e-3);
		c += (d * e * reach + rad * r1 + sd * VERTEX.y * 0.055) * S;
		fade = 1.0 - smoothstep(0.35, 1.0, u);
	} else if (kind < 3.5) {
		float go = len * (1.0 - exp(-t * 5.0)) / 5.0;
		vec3 p = ax * (0.3 + go) + vec3(0.0, -2.2 * t * t, 0.0) * step(kind, 2.5);
		vec3 rx = normalize(cross(vec3(0.0, 1.0, 0.0), view));
		vec3 ry = cross(view, rx);
		if (kind < 2.5) {
			float a = rnd * 20.0 + t * (rnd - 0.5) * 16.0;
			vec3 qx = rx * cos(a) + ry * sin(a);
			vec3 qy = (ry * cos(a) - rx * sin(a)) * (0.4 + 0.6 * abs(cos(t * 5.0 + rnd * 9.0)));
			p += (qx * VERTEX.x + qy * VERTEX.y) * mix(0.09, 0.20, fract(rnd * 7.3)) * (1.0 - smoothstep(0.6, 1.0, u));
		} else {
			vec3 sd = cross(ax, view);
			sd /= max(length(sd), 1e-3);
			p += ax * VERTEX.x * (0.10 + 0.035 * len * exp(-t * 5.0)) + sd * VERTEX.y * 0.035;
		}
		c += p * S;
		fade = 1.0 - smoothstep(0.45, 1.0, u);
	} else {
		vec3 rx = normalize(cross(vec3(0.0, 1.0, 0.0), view));
		c += (rx * VERTEX.x + cross(view, rx) * VERTEX.y) * S * 1.5 * (0.75 + 0.35 * burst) + view * 0.5 * S;
		// 来的那一侧（−d）在这张面片上朝哪边：那边偏橙粉
		facet = 0.5 - 0.5 * dot(rx * VERTEX.x + cross(view, rx) * VERTEX.y, d);
		fade = pow(1.0 - clamp(t / (life * 0.55), 0.0, 1.0), 1.5);
	}
	VERTEX = (VIEW_MATRIX * vec4(c, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	const vec3 white = vec3(0.94, 0.98, 1.0);
	vec3 hot = mix(col.rgb, vec3(0.45, 0.85, 1.0), 0.6);
	vec3 deep = col.rgb * vec3(0.35, 0.30, 0.75) + vec3(0.02, 0.0, 0.12);
	vec3 orange = vec3(1.0, 0.52, 0.20);
	float u = clamp(t / life, 0.0, 1.0);
	vec3 c = vec3(0.0);
	float a = 0.0;
	if (kind < 0.5) {
		// 晶片：棱面一明一暗，棱上一道亮边；根上被中间的光烧白，尖上最先溶掉
		float e = min(pq.x, 1.0 - pq.x);
		float edge = 1.0 - smoothstep(0.0, 0.09 + fwidth(pq.x), e);
		float n = texture(nz_a, vec2(pq.x * 0.35 + rnd * 5.0, pq.y * 0.7 + rnd)).b;
		float left = (1.0 - pq.y) * 0.7 + n * 0.5 + 0.1;                     // 尖上小、根上大
		float cut = smoothstep(0.28, 1.0, u) * 1.4;
		float live = smoothstep(cut - 0.02, cut + 0.10, left + 0.02);
		c = mix(deep, hot, 0.20 + 0.65 * facet + 0.25 * n);
		c = mix(c, white, clamp(edge * 0.75 + (1.0 - smoothstep(0.0, 0.45, pq.y)) * 0.7 * (1.0 - u), 0.0, 1.0));
		a = (0.42 + 0.30 * facet + 0.45 * edge) * live * (1.0 - smoothstep(0.75, 1.0, u));
		c *= 1.05;
	} else if (kind < 1.5) {
		float y = pq.y * 2.0 - 1.0;
		float g = exp(-y * y * 7.0) * smoothstep(0.0, 0.12, pq.x) * (1.0 - smoothstep(0.55, 1.0, pq.x));
		c = mix(hot, white, exp(-y * y * 24.0) * 0.8);
		a = g * fade;
	} else if (kind < 2.5) {
		vec2 p = abs(pq * 2.0 - 1.0);
		float m = max(p.x, p.y);
		float fw = fwidth(m) + 0.02;
		float line = smoothstep(0.68 - fw, 0.68, m) * (1.0 - smoothstep(0.9, 0.9 + fw, m));
		c = mix(orange, vec3(1.0, 0.82, 0.5), fract(rnd * 3.1));
		a = (line + 0.18 * (1.0 - step(0.7, m))) * fade;
	} else if (kind < 3.5) {
		vec2 p = pq * 2.0 - 1.0;
		float g = exp(-p.y * p.y * 5.0) * (1.0 - p.x * p.x);
		c = mix(rnd > 0.85 ? orange : hot, white, g * 0.6) * 1.15;
		a = g * fade;
	} else {
		vec2 p = pq * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.y, p.x);
		float ray = texture(nz_a, vec2(ang * 0.4775, r * 0.10 - t * 0.5 + rnd)).b;
		float core = exp(-r * r * 26.0);
		float glow = exp(-r * r * 5.5) * (0.55 + 0.75 * ray) * smoothstep(1.0, 0.7, r);
		vec3 gc = mix(hot, vec3(1.0, 0.55, 0.42), smoothstep(0.50, 0.68, facet));
		c = (mix(gc, white, clamp(core * 1.3, 0.0, 1.0)) * (core * 1.2 + glow * 0.75)) * fade;
		ALBEDO = c;
		ALPHA = clamp(core * 0.9 + glow * 0.35, 0.0, 1.0) * fade;
	}
	if (kind < 3.5) {
		a = clamp(a, 0.0, 1.0);
		ALBEDO = c * a;
		ALPHA = a * (kind < 0.5 ? 0.85 : 0.5);
	}
}
