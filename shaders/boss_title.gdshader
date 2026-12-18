shader_type canvas_item;
render_mode unshaded, blend_mix;
// Boss 登场题名的立体字（scripts/vivid/boss_title.gd，2026-12-17）。
// 整行字是一张画布网格（一次绘制，不用 SubViewport）：顶点着色器里按字转、整块转，再做透视投影。
// 画布没有深度缓冲，靠画的先后：先全部侧面、后全部正面；背对镜头的侧面透明。边上多一圈 1 像素的羽化边当抗锯齿。
//   VERTEX = 字内坐标（字号为 1，y 朝上）  UV = (0 正面 / 1 背面, 第几个字)  COLOR = (法线 x, 法线 y, 1 正面 / 0 侧面, 1 羽化边的外沿)

const int MAX_CH = 12;
uniform vec4 g_pos[MAX_CH];          // 每个字：xyz 位置（字号为 1），w 露出多少（0 看不见 … 1 全露）
uniform vec4 g_rot[MAX_CH];          // 每个字：x 左右转，y 上下转，z 大小
uniform vec2 tilt = vec2(0.0);       // 整块：左右转，上下转
uniform vec3 shift = vec3(0.0);      // 整块：位移
uniform vec2 center = vec2(800.0, 400.0);
uniform float px = 190.0;            // 字号（界面单位）
uniform float aa = 1.0;              // 一个屏幕像素合多少界面单位
uniform float cam = 4.2;             // 镜头离字面多远（字号为 1）：越小透视越强
uniform float depth = 0.24;          // 字有多厚
uniform vec3 face_lo : source_color = vec3(0.85, 0.88, 1.0);
uniform vec3 side_hi : source_color = vec3(0.6, 0.4, 0.9);
uniform vec3 side_lo : source_color = vec3(0.1, 0.08, 0.2);
uniform float sheen = -2.0;          // 一道亮光扫到哪（横坐标，字号为 1）

varying vec2 v_loc;
varying vec3 v_k;                    // x 正面？ y 不透明度 z 侧面明暗
varying vec3 v_s;                    // x 深度 0..1  y 露出多少  z 整行里的横坐标

vec3 turn(vec3 p, vec2 a) {
	float c = cos(a.x);
	float s = sin(a.x);
	p = vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
	c = cos(a.y);
	s = sin(a.y);
	return vec3(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

void vertex() {
	int i = int(UV.y + 0.5);
	vec4 gp = g_pos[i];
	vec4 gr = g_rot[i];
	vec2 n2 = COLOR.xy * 2.0 - 1.0;
	vec3 p = turn(vec3(VERTEX * gr.z, -UV.x * depth * gr.z), gr.xy) + gp.xyz;
	v_s = vec3(UV.x, gp.w, p.x);
	p = turn(p, tilt) + shift;
	vec3 n = turn(turn(vec3(n2, 0.0), gr.xy), tilt);
	float front = step(0.5, COLOR.z);
	float seen = step(0.0, dot(n, vec3(0.0, 0.0, cam) - p));
	v_loc = VERTEX;
	v_k = vec3(front, (1.0 - COLOR.w) * max(front, seen), 0.5 + 0.5 * dot(n, vec3(-0.36, 0.8, 0.48)));
	vec2 q = center + vec2(p.x, -p.y) * (cam / max(cam - p.z, 0.2)) * px;
	VERTEX = q + normalize(vec2(n.x, -n.y) + vec2(1e-5, 0.0)) * COLOR.w * aa * 1.2;
}

void fragment() {
	// 露出：横着切成几条，每条从下往上展开 / 收起
	float row = fract(v_loc.y * 7.0 + 0.5);
	float w = fwidth(v_loc.y) * 7.0;
	float open = v_s.y >= 0.999 ? 1.0 : clamp((v_s.y - row) / max(w, 0.001) + 0.5, 0.0, 1.0) * step(0.001, v_s.y);
	vec3 face = mix(face_lo, vec3(1.0), smoothstep(-0.5, 0.12, v_loc.y));
	float b = (v_s.z - sheen + v_loc.y * 0.3) / 0.16;
	face = mix(face, vec3(1.0), exp(-b * b));
	vec3 side = mix(side_hi, side_lo, smoothstep(0.0, 1.0, v_s.x)) * mix(0.5, 1.25, v_k.z);
	side += side_hi * exp(-b * b) * 0.6 * (1.0 - v_s.x);
	COLOR = vec4(mix(side, face, v_k.x), v_k.y * open);
}
