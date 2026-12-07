// 雷神宙斯 · 细火花（lz_vfx.gd 搭的网格，一个网格一次画完；飞行全在顶点着色器里算，脚本只推一个时钟）。
// 每颗火花是一条沿着自己轨迹弯的细带子（几节）：头最亮、往尾巴淡下去，受重力和阻力；少数几颗带一点光谱色。
//   mode 0 迸射：从 VERTEX 出发，初速度 CUSTOM0.xyz（米 / 秒；法线通道会被压成单位向量，存不了大小）
//   mode 1 聚拢：从 VERTEX 飞到 VERTEX + CUSTOM0.xyz（凝矛时光屑往中轴收），越近越快越亮
//   CUSTOM0.w = 这一颗的尾巴长度倍数（0 当 1；少数几颗拖很长的细弧线）
// 顶点：UV.x 这一节在尾巴上的位置（0 头 … 1 尾）· UV.y 0 / 1 两侧 · UV2.x 晚多久出发（秒）· UV2.y 寿命（秒）
//       COLOR.r 光谱色（0 = 白，其余 = 色相）· COLOR.g 宽度倍数 · COLOR.b 亮度 · COLOR.a 阻力倍数
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform int mode = 0;
uniform vec4 col_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 col_glow : source_color = vec4(0.78, 0.88, 1.0, 1.0);
uniform float t = 0.0;
uniform vec3 gravity = vec3(0.0, -13.0, 0.0);
uniform float drag = 1.4;
uniform float trail = 0.13;      // 尾巴 = 这么多秒走过的路
uniform float width = 0.03;
uniform float power = 1.0;

varying float v_life;
varying float v_k;

vec3 lz_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void lz_out(vec3 p, float a, out vec3 alb, out float alp) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	alb = p;
	alp = a;
#else
	vec3 under = vec3(0.4 * (1.0 - a));
	alb = max(lz_lin(p + under) - lz_lin(under), vec3(0.0));
	alp = 1.0 - lz_lin(under).r / 0.1329;
#endif
}

vec3 hue(float h) {
	return clamp(abs(fract(h + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

void vertex() {
	float lt = t - UV2.x;
	float life = max(UV2.y, 0.01);
	float ph = lt / life;
	vec3 pos;
	vec3 tan;
	float alive = step(0.0, lt) * step(ph, 1.0);
	float tm = CUSTOM0.w > 0.0 ? CUSTOM0.w : 1.0;
	if (mode == 0) {
		float tk = max(lt - UV.x * trail * tm, 0.0);
		float d = max(drag * (0.5 + COLOR.a), 0.05);
		float e = exp(-d * tk);
		pos = VERTEX + CUSTOM0.xyz * (1.0 - e) / d + gravity * tk * tk * 0.5;
		tan = CUSTOM0.xyz * e + gravity * tk;
	} else {
		float q = clamp(ph - UV.x * trail * tm, 0.0, 1.0);
		float e = q * q * (0.35 + 0.65 * q);
		pos = VERTEX + CUSTOM0.xyz * e;
		tan = CUSTOM0.xyz;
	}
	vec3 pv = (MODELVIEW_MATRIX * vec4(pos, 1.0)).xyz;
	vec3 tv = (MODELVIEW_MATRIX * vec4(tan, 0.0)).xyz;
	vec3 side = cross(tv, pv);
	float sl = length(side);
	side = sl > 1e-5 ? side / sl : vec3(1.0, 0.0, 0.0);
	float px = -pv.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float w = max(width * (0.5 + COLOR.g), px * 2.6) * alive;
	// 头尖尾尖
	w *= mix(1.0, 0.3, UV.x * UV.x);
	v_life = clamp(ph, 0.0, 1.0);
	v_k = alive;
	VERTEX = pv + side * (UV.y - 0.5) * w;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float v = abs(UV.y - 0.5) * 2.0;
	float prof = 1.0 - v * v;
	float along = 1.0 - UV.x;
	float lf = mode == 0 ? (1.0 - v_life * v_life) : smoothstep(0.0, 0.25, v_life) * (0.4 + 0.6 * v_life);
	float base = lf * (0.45 + COLOR.b) * power * v_k;
	float i = prof * prof * along * sqrt(along) * base;
	// 头是过曝的白，尾巴褪成银灰（白地上看是一根根淡灰的细线，暗处看是拖着冷光的白火花）；少数几颗带光谱色
	vec3 tail_c = COLOR.r > 0.02 ? mix(vec3(0.75), hue(COLOR.r), 0.75) : col_glow.rgb * vec3(0.62, 0.64, 0.7);
	vec3 tint = mix(tail_c, col_core.rgb, along * along * along);
	float k = clamp(i * 1.6, 0.0, 1.5);
	vec3 l = tint * k;
	// 挡背景的那一份比光宽、也比光拖得长：白地 / 白光上火花有一圈灰边、尾巴是一根灰线（ref1 白光前面那些深色的碎线），暗处不受影响
	float a = clamp(prof * pow(along, 0.7) * base * 1.1, 0.0, 0.8);
	vec3 alb;
	float alp;
	lz_out(l, a, alb, alp);
	ALBEDO = alb;
	ALPHA = alp;
}
