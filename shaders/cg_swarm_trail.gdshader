// 苍鸿（剑）无量剑海：每柄飞剑身后的轨迹线（2026-12-14 夜，_tasks/sword_skills/DESIGN.md 第六版）。
// 负责人：「看不到飞剑乱飞出去的轨迹……重点优化一下飞出去的轨迹线表现」。
// 一柄剑的飞行路线是一条三次贝塞尔曲线；这里一条光带直接在顶点着色器里沿那条曲线展开（弯的，不是剑身后面一根直尾巴），
// 所有光带一张 MultiMesh 画完（scripts/heroes/cg_swarm.gd）。
//   实例变换的四列 = 曲线的四个控制点（世界坐标；不是真的变换）。
//   INSTANCE_CUSTOM = (头在曲线上的位置 0 ~ 1, 尾的位置, 头上的半宽（米）, 随机种子)；COLOR = (异色剑 0 / 1, -, -, 透明度)。
//   UV.x 横向 0 ~ 1；UV.y 0 尾 → 1 头。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec4 col_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 col_body : source_color = vec4(0.27, 0.64, 1.0, 1.0);
uniform vec4 col_deep : source_color = vec4(0.06, 0.15, 0.5, 1.0);
uniform vec4 col_glow : source_color = vec4(0.42, 0.78, 1.0, 1.0);
uniform vec4 col_alt : source_color = vec4(0.72, 0.5, 1.0, 1.0);
// 远处不细成一根看不见的线：离镜头超过 far_ref 米的那一段按距离加宽，最多 far_max 倍。0 = 不加宽（和 cg_swarm.gdshader 同一套）
uniform float far_ref = 0.0;
uniform float far_max = 3.5;
uniform float far_pow = 1.0;

varying vec4 v_col;
varying float v_seed;

void vertex() {
	vec3 p0 = MODEL_MATRIX[0].xyz;
	vec3 p1 = MODEL_MATRIX[1].xyz;
	vec3 p2 = MODEL_MATRIX[2].xyz;
	vec3 p3 = MODEL_MATRIX[3].xyz;
	vec4 cus = INSTANCE_CUSTOM;
	float f = UV.y;
	float u = mix(cus.y, cus.x, f);
	float iu = 1.0 - u;
	vec3 p = p0 * (iu * iu * iu) + p1 * (3.0 * iu * iu * u) + p2 * (3.0 * iu * u * u) + p3 * (u * u * u);
	vec3 tg = (p1 - p0) * (iu * iu) + (p2 - p1) * (2.0 * iu * u) + (p3 - p2) * (u * u);
	float tl = length(tg);
	tg = tl > 1e-5 ? tg / tl : vec3(0.0, 1.0, 0.0);
	vec3 to_cam = CAMERA_POSITION_WORLD - p;
	vec3 side = cross(tg, to_cam);
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
	// 尾巴收成一根针，头上最宽
	float w = cus.z * (0.06 + 0.94 * pow(f, 0.75)) * step(1e-4, cus.x - cus.y);
	if (far_ref > 0.0) {
		w *= clamp(pow(length(to_cam) / far_ref, far_pow), 1.0, far_max);
	}
	vec3 wp = p + side * (UV.x * 2.0 - 1.0) * w;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(to_cam, 0.0)).xyz);
	v_col = COLOR;
	v_seed = cus.w;
}

void fragment() {
	float f = UV.y;
	float sx = abs(UV.x * 2.0 - 1.0);
	vec3 body = mix(col_body.rgb, col_alt.rgb, step(0.5, v_col.r));
	// 中间一根白芯（越靠头越粗），两边剑身色，最外一圈深色勾边：亮的暗的背景上都看得见
	float core = 1.0 - smoothstep(0.1, 0.16 + 0.3 * f, sx);
	vec3 c = mix(col_deep.rgb, body, smoothstep(0.0, 0.3, f));
	c = mix(c, col_glow.rgb, smoothstep(0.45, 1.0, f) * 0.5);
	c = mix(c, col_core.rgb, core * smoothstep(0.1, 0.55, f));
	c = mix(c, col_deep.rgb, smoothstep(0.78, 0.98, sx) * 0.55);
	// 沿着轨迹几道细细的流光往后掠
	float streak = smoothstep(0.82, 1.0, fract(f * 3.0 + v_seed * 7.0 + TIME * 5.0)) * (1.0 - smoothstep(0.3, 0.7, sx));
	c = mix(c, col_core.rgb, streak * 0.6);
	float a = (1.0 - smoothstep(0.7, 1.0, sx)) * smoothstep(0.0, 0.22, f) * (0.35 + 0.65 * f);
	ALBEDO = c;
	ALPHA = clamp(a * v_col.a, 0.0, 1.0);
}
