// 拳（日曜）激光上甩出来的光须 / 墨带（2026-12-15，sn_fx.gd）。负责人的参考图：熔金的细流从光束上翻出来、打着圈甩开，旁边缠着黑色的破带子。
// 一条窄带网格（UV.x 横向 0 ~ 1、UV.y 沿带子 0 ~ 1），弯成什么样全在顶点里算：绕着光束的轴转 + 往外鼓 + 几个正弦叠出来的打卷，
// 所以脚本只在出生那一刻给一次参数，之后每帧只推 k。节点的 x / y 轴 = 垂直光束的两根轴，z 轴 = 光束方向，原点 = 出生处。
//   k 0 → 1 一生；bl 带子沿光束多长（米）；wid 半宽（米）；r0 → r1 起点 / 终点离轴多远；amp 中段往外鼓多少；turns 绕几圈；curl 打卷多大；drift 一生里往前漂多少米
//   ink 1 = 墨带（挡住后面，边上烧着一线）；0 = 熔金的须
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float k = 0.0;
uniform float seed = 0.0;
uniform float bl = 8.0;
uniform float wid = 0.3;
uniform float r0 = 0.4;
uniform float r1 = 0.6;
uniform float amp = 2.0;
uniform float turns = 0.4;
uniform float curl = 0.8;
uniform float drift = 6.0;
uniform float phase = 0.0;
uniform float ink = 0.0;
uniform float warm = 1.0;       // 芯有多白：1 = 白热（光束上甩出来的），小一点 = 露出本色（命中流光）

vec3 path(float u) {
	float an = phase + turns * 6.2831853 * u + k * 1.1;
	float r = mix(r0, r1, u) + amp * sin(3.14159 * u) * (0.35 + 0.65 * k);
	vec3 p = vec3(cos(an) * r, sin(an) * r, bl * u + drift * k);
	// 打卷：沿轴那一项够大的时候带子会自己绕回来，成一个圈
	float s = seed * 40.0;
	float e = smoothstep(0.0, 0.25, u) * curl;
	p.x += e * (sin(u * 9.0 + s + k * 2.0) * 0.6 + sin(u * 21.0 + s * 1.7) * 0.22);
	p.y += e * (cos(u * 8.0 + s * 1.3 - k * 1.6) * 0.6 + sin(u * 19.0 + s * 0.6) * 0.22);
	p.z += e * (sin(u * 11.0 + s * 2.1 + k) * 1.5);
	return p;
}

void vertex() {
	float u = UV.y;
	mat3 m = mat3(MODEL_MATRIX);
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 p = o + m * path(u);
	vec3 q = o + m * path(u + 0.015);
	vec3 tg = normalize(q - p + vec3(1e-5, 0.0, 0.0));
	vec3 sd = cross(tg, CAMERA_POSITION_WORLD - p);
	sd = sd / max(length(sd), 1e-4);
	float w = wid * pow(max(sin(3.14159 * clamp(u, 0.01, 0.99)), 0.0), 0.55);
	// 命中流光：两头收成尖，正在往前窜的那一头也是尖的（不然看着像一根平切的灯管）
	float fl = step(warm, 0.5) * (1.0 - ink);
	w *= mix(1.0, pow(max(sin(3.14159 * clamp(u, 0.0, 1.0)), 0.0), 0.8) * smoothstep(0.0, 0.5, k * 4.5 - u), fl);
	// 墨带像一条翻着面的布：宽窄跟着转
	w *= mix(1.0, 0.25 + 0.95 * abs(sin(u * 5.5 + seed * 20.0 + k * 1.5)), ink);
	VERTEX = p + sd * (UV.x - 0.5) * 2.0 * w;
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float u = UV.y;
	float ax = abs(x);
	float n = texture(nz_b, vec2(x * 0.2 + seed * 3.0, u * bl * 0.07 - k * 0.8 + seed)).g;
	float n2 = texture(nz_a, vec2(u * bl * 0.09 - k * 0.6 + seed * 2.0, x * 0.16 + seed)).r;
	// 先从根上窜出来，再从根上断掉
	float grow = 1.0 - smoothstep(k * 4.5 - 0.15, k * 4.5, u);
	float die = smoothstep(0.35, 1.0, k);
	float er = die * 1.15 * mix(1.25, 0.8, u);
	vec3 col;
	float a;
	if (ink < 0.5) {
		float b = 0.62 - ax * 1.05 + (n - 0.45) * 0.9 + (n2 - 0.5) * 0.5 - er;
		float body = smoothstep(0.0, 0.09, b) * grow;
		col = nv_ramp(clamp(0.42 + b * 1.05, 0.0, 1.0) * mix(0.7, 1.0, warm)) * 1.2 * body;
		float glow = exp(-ax * ax * 3.2) * (1.0 - ax) * grow * (1.0 - die);
		col += c_body.rgb * glow * mix(0.85, 0.42, warm);
		a = max(body * 0.95, glow * 0.1);
	} else {
		float b = 0.8 - ax + (n2 - 0.5) * 1.1 + (n - 0.5) * 0.5 - er;
		float body = smoothstep(0.0, 0.05, b) * grow;
		float rim = body * (1.0 - smoothstep(0.03, 0.2, b));
		col = vec3(0.02, 0.008, 0.032) * body + nv_ramp(0.62) * rim * 1.1;
		a = body * 0.95;
	}
	ALBEDO = nv_tone(col * gain);
	ALPHA = clamp(a, 0.0, 1.0);
}
