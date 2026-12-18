// VH-01 载具：尾灯 / 氮气拖出来的光带。网格是固定的一条（UV.x = 第几节、UV.y = 左右），位置从 pts 里取，朝着镜头展开；脚本每帧只灌一个数组。
// 2026-12-17 VS-01 负责人「夜晚的红色尾灯拖尾更细腻」重做：32 节（弯道更圆），横截面 = 一根很细的亮芯 + 外面一层柔光晕（长曝光照片里尾灯的样子），
// 不再是一条均匀的宽带；尾巴按 smoothstep 收细、收暗；night 越大芯越亮、晕越开；prism = 至臻车沿长度流动的一层虹彩（只在晕上，芯还是灯色）
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
const int N = 32;
uniform vec4 pts[32];               // 世界坐标 + 宽度倍数（0 = 断开）
uniform vec3 col = vec3(1.0, 0.15, 0.2);
uniform float width = 0.11;         // 半宽（含光晕）
uniform float power = 1.0;
uniform float night = 0.0;
uniform float prism = 0.0;
uniform float t = 0.0;
varying float v_i;
varying float v_s;
varying float v_w;

void vertex() {
	int i = int(UV.x + 0.5);
	v_i = float(i) / float(N - 1);
	v_s = UV.y * 2.0 - 1.0;
	vec4 p = pts[i];
	vec3 a = pts[max(i - 1, 0)].xyz;
	vec3 b = pts[min(i + 1, N - 1)].xyz;
	vec3 d = a - b;
	float l = length(d);
	vec3 side = cross(l > 0.001 ? d / l : vec3(0.0, 0.0, 1.0), normalize(INV_VIEW_MATRIX[3].xyz - p.xyz));
	float sl = length(side);
	side = sl > 0.001 ? side / sl : vec3(0.0);
	v_w = p.w;
	VERTEX = (VIEW_MATRIX * vec4(p.xyz + side * v_s * width * p.w * mix(1.0, 0.45, v_i), 1.0)).xyz;
}

void fragment() {
	float s = abs(v_s);
	float tt = clamp(1.0 - v_i, 0.0, 1.0);
	float fade = tt * tt * (3.0 - 2.0 * tt);
	float core = exp(-s * s * 46.0);
	float halo = exp(-s * s * 5.0) * (0.22 + 0.48 * night) * (1.0 - s);
	float a = (core * (0.85 + 0.55 * night) + halo) * fade * max(v_w, 0.0) * power;
	// 芯靠车那一段偏白一点（灯丝），往后回到灯色
	vec3 c = mix(col, mix(col, vec3(1.0, 0.92, 0.92), 0.6), core * (1.0 - v_i) * 0.7);
	if (prism > 0.0) {
		vec3 h = 0.5 + 0.5 * cos(6.2831853 * (v_i * 1.6 - t * 0.7 + vec3(0.0, 0.33, 0.67)));
		c = mix(c, h, prism * 0.6 * (1.0 - core));
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	c = pow(max(c, vec3(0.0)), vec3(2.2));
#endif
	ALBEDO = c * a;
}
