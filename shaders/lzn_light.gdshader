// 上古传承「雷神宙斯」画面节点（雷矛 / 雷影 / 裂隙 / 雷桩 / 雷冠）的「光」：一个着色器画所有发光的东西。
// 2026-12-07 第二版美术方向（_tasks/inherit/leishen_zeus/ART_DIRECTION.md）：电影感的白炽雷光 —— 过曝白芯 + 柔和辉光 + 一丝光谱细边，
// 不描边、不硬切。预乘混合一遍画完：屏幕 = 光 + (1 − 遮挡) × 背景。
//   光     = 白芯 + 辉光（加色；兼容渲染器没有 HDR 泛光，辉光就是这里画出来的）
//   遮挡   = 「压暗垫」：光周围把背景压暗一点（镜头对着强光收了光圈的感觉）—— 白格子地 / 天空这种亮背景上白光才立得住
// shape（顶点怎么摆）：0 光带 = 沿中轴、永远侧对镜头的带子（NORMAL = 中轴方向，UV.x = 0 / 1 两侧，UV.y = 沿长度，UV2.x = 这一点的相对半宽，UV2.y = 这一点的亮度）
//                      1 光片 = 永远正对镜头的方片（节点 / 粒子的缩放 = 大小；粒子的 angle = 转角）   2 原样 = 网格怎么建就怎么摆（贴地光斑、裂口）
// kind（像素怎么画）：0 线（芯 + 两侧辉光）· 1 圆光 · 2 横向光斑（变形镜头那种细长横线）· 3 四芒星 · 4 烟团 · 5 裂口（黑口子 + 白热唇边 + 光谱色散）· 6 地面灼痕
// 噪声一律查 assets/inherit/leishen_zeus/lzn_noise.png（R 柔 / G 细丝 / B 细碎），不现算。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform int shape = 0;
uniform int kind = 0;
uniform vec3 col_core = vec3(1.0);             // 颜色都按「显示出来的样子」写（不标 source_color，脚本传 Vector3）
uniform vec3 col_glow = vec3(0.78, 0.88, 1.0);
uniform vec3 col_dark = vec3(0.03, 0.035, 0.05);
uniform vec3 col_haze = vec3(0.54, 0.6, 0.68);   // 光晕的颜色：光周围不是纯加亮，而是往这个灰蓝「混」过去 —— 暗背景上是辉光，亮背景上是一圈压暗的薄霭，白芯两头都立得住
uniform float width = 0.1;          // 光带：最宽处的半宽（米，含辉光）
uniform float core_w = 0.2;         // 芯占半宽的几成
uniform float core_k = 1.0;         // 白芯多亮（0 = 只要光晕）
uniform float glow_k = 0.6;         // 辉光多亮
uniform float shade = 0.0;          // 压暗垫多重（0 = 纯加色）
uniform float fringe = 0.0;         // 光谱细边多重
uniform float bright = 1.0;
uniform float px_min = 1.3;         // 光带的芯在屏幕上最细几个像素（远了读得出）
uniform float flow = 0.0;           // 沿长度的明暗流动多快
uniform float noise_k = 0.0;        // 明暗起伏 / 侵蚀多重
uniform float noise_scale = 1.0;
uniform float reveal = 2.0;         // 光带：沿长度画出来多少（≥ 1.2 = 全画）
uniform float push = 0.0;           // 深度沿视线往后推几米（屏幕位置不变）：背光片垫到人身后
uniform float roll = 0.0;           // 光片：转角
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
instance uniform float fade : instance_index(0) = 1.0;  // 整体强度（光 + 遮挡一起）
instance uniform float wk : instance_index(1) = 1.0;    // 光带宽度倍率
instance uniform float seed : instance_index(2) = 0.0;
instance uniform float open : instance_index(3) = 1.0;  // 裂口张开几成 / 灼痕多烫

varying float v_core;
varying float v_br;
varying float v_seed;
varying float v_life;

vec3 lzn_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// 颜色按「显示出来的样子」写：兼容渲染器在显示色空间里混合，原样给；Forward+ 在线性空间混合，按「背后是中等亮度」换成等效的线性加数
vec3 lzn_out(vec3 p, float a) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return p;
#else
	vec3 under = vec3(0.4) * (1.0 - a);
	return max(lzn_lin(p + under) - lzn_lin(vec3(0.4)) * (1.0 - a), vec3(0.0));
#endif
}

vec3 lzn_spec(float t) {
	return clamp(abs(fract(t + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

float lzn_lor(float a, float k) {
	// 洛伦兹衰减，a = 1 处正好到 0
	return max((1.0 / (1.0 + k * a * a) - 1.0 / (1.0 + k)) * (1.0 + k) / k, 0.0);
}

void vertex() {
	v_core = core_w;
	v_br = 1.0;
	v_seed = seed + INSTANCE_CUSTOM.z * 7.31;
	v_life = INSTANCE_CUSTOM.y;
	vec3 vp;
	if (shape == 0) {
		vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 ax = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		float al = length(ax);
		ax = al > 1e-6 ? ax / al : vec3(0.0, 0.0, 1.0);
		float dist = max(length(vp), 0.01);
		vec3 sd = cross(ax, -vp / dist);
		float sl = length(sd);
		sd = sl > 1e-4 ? sd / sl : vec3(1.0, 0.0, 0.0);
		float px = dist * 2.0 / max(abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y, 1.0);   // 这一深度上一个像素多少米（Vulkan 的投影 Y 是反的：取绝对值）
		float hw = UV2.x * width * wk;
		float taper = smoothstep(0.0, 0.3, UV2.x);
		float cw = max(hw * core_w, px_min * px * 0.5 * taper);
		hw = max(hw, cw * 4.5);
		v_core = cw / max(hw, 1e-5);
		v_br = UV2.y;
		vp += sd * (UV.x * 2.0 - 1.0) * hw;
	} else if (shape == 1) {
		vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
		vec2 s = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
		float rt = roll + INSTANCE_CUSTOM.x;
		float cr = cos(rt);
		float sr = sin(rt);
		vec2 q = VERTEX.xy * s;
		vp = c + vec3(q.x * cr - q.y * sr, q.x * sr + q.y * cr, 0.0);
	} else {
		vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
	vec4 clip = PROJECTION_MATRIX * vec4(vp, 1.0);
	if (push != 0.0) {
		float len = max(length(vp), 0.01);
		vec4 far = PROJECTION_MATRIX * vec4(vp * ((len + push) / len), 1.0);
		clip.z = far.z / far.w * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = UV.y * 2.0 - 1.0;
	float a = abs(x);
	vec3 light = vec3(0.0);
	float occ = 0.0;
	if (kind == 0) {
		float fl = texture(noise_tex, vec2(UV.y * noise_scale * 0.7 + v_seed, TIME * flow + v_seed * 0.37)).r;
		float m = mix(1.0, 0.45 + 1.1 * fl, noise_k) * v_br;
		vec3 nz = texture(noise_tex, vec2(UV.y * noise_scale * 0.9 - v_seed, x * 0.19 + TIME * flow * 0.25)).rgb;
		float core = smoothstep(v_core, v_core * 0.45, a) * core_k;
		float inner = smoothstep(min(v_core * 3.6, 1.0), v_core * 0.8, a);
		inner *= inner;
		float halo = pow(1.0 - a, 1.6) * (0.66 + 0.6 * nz.r) * min(v_br, 1.0);
		float ah = clamp(shade * halo, 0.0, 1.0);
		light = col_core * core * (0.8 + 0.2 * m) + col_glow * inner * glow_k * m + col_haze * ah;
		// 光谱细边：贴着白芯外面，一侧偏红橙、一侧偏青紫（光被劈开）
		float fb = smoothstep(v_core * 0.9, v_core * 1.5 + 0.01, a) * smoothstep(min(v_core * 3.2 + 0.05, 1.0), v_core * 1.5, a);
		vec3 sp = lzn_spec(x < 0.0 ? mix(0.09, 0.0, a) : mix(0.52, 0.72, a));
		light += sp * fb * fringe * m;
		occ = ah + inner * 0.55 + core;
		float rv = 1.0 - smoothstep(reveal - 0.12, reveal, UV.y);
		light *= rv;
		occ *= rv;
	} else if (kind == 1) {
		float r = length(vec2(x, y));
		float core = core_w > 0.0005 ? smoothstep(core_w, core_w * 0.3, r) * core_k : 0.0;
		float inner = lzn_lor(min(r, 1.0), 14.0);
		float ah = clamp(shade * smoothstep(1.0, 0.1, r), 0.0, 1.0);
		light = col_core * core + col_glow * inner * glow_k + col_haze * ah;
		occ = ah + inner * 0.4 + core;
	} else if (kind == 2) {
		float ay = abs(y);
		float line = exp(-ay * ay / max(core_w * core_w, 1e-4) * 3.0) * pow(max(1.0 - a, 0.0), 2.4);
		float halo = lzn_lor(min(length(vec2(x * 3.0, y)), 1.0), 10.0) * 0.5;
		float edge = smoothstep(1.0, 0.6, ay);
		light = (col_core * line + col_glow * (halo + line * 0.4) * glow_k) * edge;
		// 光斑两头带一点鬼影色（变形镜头的蓝 / 暖）
		light += lzn_spec(0.55 + 0.12 * x) * line * fringe * smoothstep(0.15, 0.7, a) * edge;
		occ = 0.0;
	} else if (kind == 3) {
		float ay = abs(y);
		float cw2 = max(core_w * core_w, 1e-4);
		float h = exp(-ay * ay / cw2 * 3.0) * pow(max(1.0 - a, 0.0), 2.6);
		float v = exp(-a * a / cw2 * 3.0) * pow(max(1.0 - ay, 0.0), 2.6) * 0.7;
		float r = length(vec2(x, y));
		float dot_ = smoothstep(core_w * 2.2, 0.0, r);
		light = col_core * (max(h, v) + dot_) + col_glow * lzn_lor(min(r, 1.0), 20.0) * glow_k;
		light += lzn_spec(0.6 + 0.2 * x) * max(h, v) * fringe * smoothstep(0.1, 0.6, r);
		occ = shade * smoothstep(0.8, 0.1, r);
	} else if (kind == 4) {
		// 烟团：柔边的一团，噪声只管把轮廓揉歪、里面起一点浓淡（越老越淡越散）；颜色 = 烟色，靠光的一侧被照亮一点
		float r = length(vec2(x, y));
		vec2 nuv = vec2(x, y) * 0.16 * noise_scale + vec2(v_seed, v_seed * 1.7);
		vec3 nz = texture(noise_tex, nuv).rgb;
		float body = smoothstep(1.0, 0.05, r + (nz.r - 0.5) * (0.55 + 0.35 * v_life));
		body *= body * (0.55 + 0.75 * nz.r) * (1.0 - 0.5 * v_life);
		float al = clamp(body, 0.0, 1.0);
		vec3 sm = col_glow * (0.78 + 0.34 * nz.r + 0.16 * y);
		light = sm * al + col_core * glow_k * al * smoothstep(0.9, 0.0, r) * (1.0 - v_life);
		occ = al;
	} else if (kind == 5) {
		// 裂口：|x| < 唇 = 黑口子；唇 = 白热的一道细线；唇外 = 一层柔光 + 贴着唇的一丝光谱色散。open 0 = 只剩中间一道白热细缝
		float v = UV.y;
		float env = pow(max(sin(3.14159 * clamp(v, 0.0, 1.0)), 0.0), 0.55);
		float n1 = texture(noise_tex, vec2(v * 0.34 * noise_scale + v_seed, TIME * flow + v_seed)).r;
		float n2 = texture(noise_tex, vec2(v * 0.85 * noise_scale - v_seed, TIME * flow * 0.7 + 0.37)).r;
		float n3 = texture(noise_tex, vec2(v * 0.52 * noise_scale + v_seed * 2.3, 0.71 - TIME * flow * 0.8)).r;
		float side = step(0.0, x);
		// 两片唇各走各的起伏（低频：几处大的折，不是毛边）
		float jl = (n1 - 0.5) * 1.1 + (n2 - 0.5) * 0.45;
		float jr = (n3 - 0.5) * 1.1 + (n2 - 0.5) * 0.45;
		float lip = open * env * 0.5 * clamp(1.0 + mix(jl, jr, side) * 1.1, 0.25, 1.7);
		float off = (n1 - 0.5) * 0.2 * env * open;
		float d = abs(x - off) - lip;
		float hair = mix(0.028, 0.02, open) * (0.45 + 0.55 * env);
		float core = smoothstep(hair, hair * 0.3, abs(d)) * step(0.001, env);
		float inside = smoothstep(0.0, -hair * 0.6, d) * step(0.02, open);
		float dn = clamp(max(d, 0.0) / 0.5, 0.0, 1.0);
		float outg = lzn_lor(dn, 18.0) * (0.35 + 0.65 * open) * env;
		float heat = 0.85 + 0.3 * n2;
		light = col_core * core * heat + col_glow * outg * glow_k * (1.0 - inside);
		// 色散：贴着白边外面很窄的一条（左唇红 → 橙，右唇青 → 紫），掺一点白，不是彩带
		float od = clamp(max(d, 0.0) / 0.2, 0.0, 1.0);
		float band = smoothstep(0.0, 0.3, od) * (1.0 - od) * (1.0 - od) * 3.4;
		vec3 sp = mix(lzn_spec(mix(0.0, 0.1, od) + side * (0.55 + 0.15 * od)), vec3(1.0), 0.25);
		light += sp * band * fringe * (1.0 - inside) * env * (0.35 + 0.65 * open);
		// 口子里：近黑，贴着唇的里侧有一点被吸进去的冷光
		float deep = smoothstep(-0.16, 0.0, d) * 0.22 + n2 * 0.03;
		vec3 hole = col_dark + col_glow * deep;
		light = mix(light, hole, inside * (1.0 - core));
		float ah5 = clamp(shade * outg * 1.6, 0.0, 1.0) * (1.0 - inside);
		light += col_haze * ah5;
		occ = max(inside, core * 0.85) + ah5;
		float ends = smoothstep(0.0, 0.1, v) * smoothstep(1.0, 0.9, v) * smoothstep(1.0, 0.8, a);
		light *= ends;
		occ *= ends;
	} else {
		// 地面灼痕：中心烧白 + 往外的放射细丝 + 外圈一圈焦暗。open = 多烫（1 刚落地 … 0.25 余温）
		float r = length(vec2(x, y));
		float ang = atan(y, x) / 6.28318;
		vec3 nz = texture(noise_tex, vec2(ang * 3.0 + v_seed, r * 0.55 * noise_scale - TIME * flow)).rgb;
		float nr = texture(noise_tex, vec2(x, y) * 0.31 + v_seed).r;
		float edge = r + (nr - 0.5) * 0.35;
		float hot = smoothstep(core_w * (0.6 + 0.8 * open), 0.0, edge);
		float rays = nz.g * smoothstep(1.0, 0.25, r) * smoothstep(0.02, 0.3, r);
		float glow = lzn_lor(min(edge, 1.0), 9.0);
		light = col_core * (hot + rays * 0.55 * open) + col_glow * glow_k * (glow * (0.35 + 0.65 * open) + rays * 0.35);
		float ring = smoothstep(1.0, 0.72, edge) * smoothstep(0.2, 0.6, edge);
		occ = shade * ring * (0.6 + 0.4 * nz.r) + hot * 0.7;
	}
	float f = fade * COLOR.a;
	light *= bright * f * COLOR.rgb;
	occ = clamp(occ * f, 0.0, 1.0);
	ALBEDO = lzn_out(light, occ);
	ALPHA = occ;
}
