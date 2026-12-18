shader_type spatial;
// 学院夜空的流星（2026-12-14，ac_meteors.gd 一颗一个材质）：网格是一条带子，UV.x 从头（负的那一小截是头的光晕）到尾 0..1、UV.y 横向 -1..1；
// 顶点里按镜头把带子转过来正对着看，尾巴往下垂一点点（像划出一道弧）。片元：白亮的头 + 十字星芒、由白转色的渐细尾、尾巴里一闪一闪的星屑。
// 全部叠加（blend_add），不受雾，天黑了才有（ac_meteors 管）。
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;

uniform vec3 head = vec3(0.0);
uniform vec3 dir = vec3(1.0, 0.0, 0.0);    // 头往哪飞（单位向量）
uniform float len = 200.0;                 // 现在尾巴多长（米）
uniform float travel = 0.0;                // 头一共飞了多远：星屑钉在天上不跟着滑
uniform float width = 1.4;                 // 尾巴根部芯子的半宽（米）
uniform float bright = 1.0;                // 整体亮度（出生淡入、燃尽淡出、夜深浅）
uniform float head_k = 1.0;                // 头的亮度（燃尽前闪一下、之后熄掉，尾巴留着慢慢散）
uniform vec3 c1 : source_color = vec3(0.55, 0.85, 1.0);
uniform vec3 c2 : source_color = vec3(0.85, 0.45, 1.0);
uniform float seed = 0.0;

varying float vu;
varying float va;     // 离头多远（米，头前面为负）
varying float vd;     // 离中线多远（米，带符号）
varying float vw;

vec3 C(vec3 s) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return s;
#else
	return pow(max(s, vec3(0.0)), vec3(2.2));
#endif
}

float h21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p))) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

void vertex() {
	float u = UV.x;
	float hr = width * 5.0;
	float along = u < 0.0 ? u / 0.06 * hr : u * len;
	vec3 p = head - dir * along;
	p.y -= pow(max(u, 0.0), 2.0) * len * 0.035;
	float w = u < 0.0 ? hr : mix(hr, width * 2.6, pow(clamp(u, 0.0, 1.0), 0.45));
	vec3 side = normalize(cross(dir, p - CAMERA_POSITION_WORLD));
	VERTEX = p + side * UV.y * w;
	vu = u;
	va = along;
	vd = UV.y * w;
	vw = w;
}

void fragment() {
	float u = clamp(vu, 0.0, 1.0);
	float d = abs(vd);
	float edge = 1.0 - smoothstep(0.75, 1.0, abs(vd) / vw);
	// 尾巴：细芯 + 外面一层柔光，越往后越细越淡
	float cw = width * mix(0.8, 0.22, pow(u, 0.8));
	float fade = pow(1.0 - u, 1.25) * smoothstep(0.0, 0.03, vu + 0.03);
	float core = exp(-(d * d) / (cw * cw) * 2.2) * fade;
	float glow = exp(-(d * d) / (cw * cw * 14.0)) * pow(1.0 - u, 1.8) * 0.55;
	// 头：亮点 + 两层光晕 + 十字星芒（顺着飞的方向长一点）
	float hd = length(vec2(va, d));
	float hg = exp(-hd / (width * 0.45)) * 2.6 + exp(-hd / (width * 1.6)) * 0.6;
	float sp = exp(-abs(va) / (width * 3.2)) * exp(-d / (width * 0.10)) + exp(-d / (width * 2.0)) * exp(-abs(va) / (width * 0.10));
	hg = (hg + sp * 0.9) * head_k;
	// 星屑：钉在天上的格子里，一格最多一颗，闪着、往后越来越稀
	float s = travel - va;
	vec2 cell = vec2(s / (width * 1.6), (vd + vw) / (width * 1.1));
	vec2 id = floor(cell) + vec2(seed * 17.0, 0.0);
	vec2 f = fract(cell) - 0.5;
	vec2 o = vec2(h21(id + 11.0), h21(id + 23.0)) - 0.5;
	float r = length((f - o * 0.6) * vec2(3.0, 2.4));
	float tw = 0.55 + 0.45 * sin(TIME * (6.0 + 9.0 * h21(id + 5.0)) + h21(id) * 6.28);
	float dust = (1.0 - smoothstep(0.0, 0.35, r)) * step(0.62, h21(id + 7.0)) * tw;
	dust *= smoothstep(0.02, 0.12, u) * pow(1.0 - u, 0.8) * (1.0 - smoothstep(0.2, 0.95, d / vw));
	// 颜色：头白 → c1 → 尾梢 c2
	vec3 col = mix(vec3(1.0, 0.98, 0.95), c1, smoothstep(0.0, 0.22, u));
	col = mix(col, c2, smoothstep(0.30, 0.95, u));
	vec3 dc = mix(vec3(1.0), mix(c1, c2, u), 0.45);
	vec3 e = col * (core * 2.6 + glow * 1.2) + vec3(1.0, 0.97, 0.92) * hg + dc * dust * 2.6;
	ALBEDO = C(e * bright * edge);
}
