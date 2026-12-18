// 备战页的流光星空（2026-12-10，用户给的参考：角色装备界面那种流光星空背景）。
// 层次：竖直底色 → 两层噪声星云（粉 / 青，慢慢漂）→ 两道斜着飘过去的「流光」→ 远近两层星（近的带十字光芒）→ 一层往上飘的小光点 → 暗角。
// 镜头：pan / zoom 由页面在「聚焦到某件装备」时补间；每层按 parallax 跟得不一样快，镜头一推就有纵深。warp > 0 时星星顺着镜头方向拉成短线。
// 星星闪得很慢、幅度小（负责人不喜欢「一闪闪的」）；噪声用整数哈希（docs/09：sin 哈希放大会碎成块）。
// 2D 在两档渲染器里都是 sRGB 空间，这里不写 gamma 分支。
shader_type canvas_item;
render_mode unshaded;

uniform vec2 view = vec2(1600.0, 900.0);   // 页的大小（像素）
uniform vec2 pan = vec2(0.0, 0.0);         // 镜头平移（页像素，正 = 往右下看）
uniform float zoom = 1.0;
uniform float warp = 0.0;                  // 0..1：冲刺时星星拉线
uniform vec2 warp_c = vec2(800.0, 450.0);  // 拉线的中心（镜头冲向的点，页像素）
uniform vec4 tint = vec4(0.55, 0.42, 1.0, 1.0);   // 详情页按装备品质染一点颜色
uniform float tint_k = 0.0;
uniform vec2 glow_c = vec2(800.0, 500.0);  // 舞台中央那团暖光
uniform float glow_k = 1.0;
uniform float lite = 0.0;                  // 1 = 手机省电档：星云两层八度、去掉一层星

uint ihash(uint x) {
	x ^= x >> 16u;
	x *= 2146121005u;
	x ^= x >> 15u;
	x *= 2221713035u;
	x ^= x >> 16u;
	return x;
}

float h21(vec2 p) {
	ivec2 i = ivec2(floor(p)) + ivec2(65536, 65536);
	uint u = ihash(uint(i.x) * 1597334677u ^ ihash(uint(i.y) + 374761393u));
	return float(u >> 8u) * (1.0 / 16777216.0);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = h21(i);
	float b = h21(i + vec2(1.0, 0.0));
	float c = h21(i + vec2(0.0, 1.0));
	float d = h21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, int oct) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		if (k >= oct) {
			break;
		}
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return s;
}

// 某一层视差下，屏幕像素对应的「世界」坐标
vec2 world(vec2 px, float f) {
	vec2 c = view * 0.5;
	float z = pow(max(zoom, 0.01), f);
	return (px - c) / z + c + pan * f;
}

// 一层星：cell 格子边长（世界像素），dens 有星的概率，rad 半径，flare 十字光芒强度
vec3 stars(vec2 wp, vec2 px, float cell, float dens, float rad, float flare, float seed, vec3 col_a, vec3 col_b, float z) {
	vec2 g = wp / cell;
	vec2 id = floor(g);
	float h = h21(id + seed);
	if (h > dens) {
		return vec3(0.0);
	}
	vec2 sp = vec2(h21(id + seed + 13.7), h21(id + seed + 41.3)) * 0.56 + 0.22;
	vec2 d = (fract(g) - sp) * cell * z;            // 到星心的屏幕像素
	float sz = rad * (0.45 + 1.1 * h21(id + seed + 7.7)) * mix(1.0, z, 0.5);
	// 冲刺拉线：沿着「从 warp_c 指向这颗星」的方向拉长
	vec2 dir = normalize(px - warp_c + vec2(0.001, 0.0));
	float along = dot(d, dir);
	float side = dot(d, vec2(-dir.y, dir.x));
	along /= 1.0 + warp * 9.0;
	float r2 = (along * along + side * side) / (sz * sz);
	float core = exp(-r2 * 1.6);
	float tw = 0.78 + 0.22 * sin(TIME * (0.35 + 0.8 * h21(id + 3.3)) + 6.2831 * h21(id + 5.1));
	float f = 0.0;
	if (flare > 0.0 && h < dens * 0.22) {
		// 亮的那几颗：细十字光芒（只在不冲刺时）
		float fx = exp(-abs(d.y) / (sz * 0.18)) * max(0.0, 1.0 - abs(d.x) / (sz * 5.5));
		float fy = exp(-abs(d.x) / (sz * 0.18)) * max(0.0, 1.0 - abs(d.y) / (sz * 5.5));
		f = (fx + fy) * flare * (1.0 - warp);
	}
	vec3 col = mix(col_a, col_b, h21(id + seed + 2.9));
	return col * (core + f) * tw;
}

void fragment() {
	vec2 px = UV * view;
	vec2 uv = px / view;
	float t = TIME;
	int oct = lite > 0.5 ? 2 : 4;

	// ---- 底色：上深靛 → 中皇家蓝紫 → 下偏洋红
	vec3 c_top = vec3(0.035, 0.05, 0.17);
	vec3 c_mid = vec3(0.12, 0.12, 0.42);
	vec3 c_low = vec3(0.36, 0.14, 0.46);
	vec3 col = mix(c_top, c_mid, smoothstep(0.0, 0.62, uv.y));
	col = mix(col, c_low, smoothstep(0.58, 1.05, uv.y));

	// ---- 星云（视差最慢）
	vec2 wn = world(px, 0.25) / view.y;
	float n1 = fbm(wn * 2.1 + vec2(t * 0.011, -t * 0.005), oct);
	float n2 = fbm(wn * 3.4 + vec2(-t * 0.008, t * 0.007) + n1 * 1.4, oct);
	vec3 neb_pink = vec3(1.0, 0.32, 0.62);
	vec3 neb_cyan = vec3(0.22, 0.72, 1.0);
	vec3 neb_vio = vec3(0.58, 0.36, 1.0);
	neb_pink = mix(neb_pink, tint.rgb, tint_k * 0.7);
	neb_cyan = mix(neb_cyan, tint.rgb, tint_k * 0.45);
	col += neb_pink * smoothstep(0.42, 0.86, n2) * 0.42 * (0.45 + uv.y);
	col += neb_cyan * smoothstep(0.5, 0.92, n1) * 0.3 * (1.2 - uv.y);
	col += neb_vio * smoothstep(0.35, 0.8, n1 * n2 * 2.0) * 0.16;
	col = mix(col, col * (0.6 + tint.rgb * 0.7), tint_k * 0.35);

	// ---- 流光：两道斜着慢慢扫过去的光带，边缘让噪声揉碎一点
	vec2 wl = world(px, 0.4) / view.y;
	vec2 sd = normalize(vec2(1.0, -0.42));
	float s1 = dot(wl, sd) - (fract(t * 0.018) * 3.2 - 0.9);
	float s2 = dot(wl, sd) - (fract(t * 0.018 + 0.53) * 3.2 - 0.9);
	float wisp = 0.45 + 0.55 * fbm(wl * vec2(5.0, 1.6) + vec2(t * 0.05, 0.0), oct);
	float band = exp(-s1 * s1 / 0.006) * 0.55 + exp(-s2 * s2 / 0.012) * 0.35;
	col += mix(vec3(0.62, 0.78, 1.0), vec3(1.0, 0.75, 0.9), uv.y) * band * wisp * 0.22;

	// ---- 舞台中央的暖光（人和装备浮着的地方）
	vec2 gd = (px - glow_c) / vec2(view.y * 0.62, view.y * 0.46);
	col += vec3(1.0, 0.62, 0.48) * exp(-dot(gd, gd) * 1.6) * 0.2 * glow_k;
	col += vec3(0.55, 0.62, 1.0) * exp(-dot(gd, gd) * 5.0) * 0.12 * glow_k;

	// ---- 星：远（密、小、视差慢）/ 近（疏、大、有十字光）
	float z_far = pow(max(zoom, 0.01), 0.5);
	float z_near = pow(max(zoom, 0.01), 0.9);
	col += stars(world(px, 0.5), px, 22.0, 0.34, 0.9, 0.0, 11.0, vec3(0.75, 0.82, 1.0), vec3(1.0, 0.92, 0.86), z_far) * 0.75;
	col += stars(world(px, 0.9), px, 64.0, 0.32, 1.5, 0.9, 37.0, vec3(1.0, 1.0, 1.0), vec3(1.0, 0.86, 0.66), z_near);
	if (lite < 0.5) {
		// 往上飘的小光点（很少、很淡）
		vec2 wm = world(px, 1.0) + vec2(sin(t * 0.3 + px.x * 0.002) * 12.0, t * 16.0);
		col += stars(wm, px, 110.0, 0.2, 1.6, 0.0, 71.0, vec3(1.0, 0.82, 0.52), vec3(1.0, 0.68, 0.8), zoom) * 0.55;
	}

	// ---- 暗角
	vec2 vq = uv - 0.5;
	col *= 1.0 - dot(vq, vq) * 0.55;
	COLOR = vec4(col, 1.0);
}
