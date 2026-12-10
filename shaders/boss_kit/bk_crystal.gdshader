// boss_kit 的晶体（地里顶出的晶刺、晶矢、界钉、碎晶、晶陨）：切面晶体网格（平面法线），不吃场景光照，按切面朝向硬切三档 +
// 尖端（局部高度 > tip）一截白光 + 很细的硬边缘光。原来亮面是浅粉、整根发白发灰（12-09 负责人嫌特效不精致），现在本体压深成品红 / 暗紫，
// 只有尖端和边亮，外面再套一层墨色描边（bk_hull，next_pass）。glow：每个切面往上提一档 / 两档（蓄力 / 刚冒出来；原来整体混白，
// 一发光就成了一根灰白柱子、没了明暗），cut：碎掉时按位置哈希一块块镂空。
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;

uniform vec4 lit : source_color = vec4(1.0, 0.42, 0.85, 1.0);
uniform vec4 mid : source_color = vec4(0.76, 0.13, 0.6, 1.0);
uniform vec4 dark : source_color = vec4(0.3, 0.07, 0.44, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.93, 0.99, 1.0);
uniform float glow = 0.0;
uniform float cut = 0.0;
uniform float tip = 0.8;

varying vec3 wpos;
varying float ly;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ly = VERTEX.y;
}

float h3(vec3 p) {
	vec3 q = floor(p * 2.5);
	return fract(sin(dot(q, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void fragment() {
	if (cut > 0.0 && h3(wpos) < cut) {
		discard;
	}
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = dot(n, normalize(vec3(-0.45, 0.8, 0.35)));
	int k = l > 0.45 ? 2 : (l > -0.15 ? 1 : 0);
	if (ly > tip) {
		k = ly > tip + 0.08 ? 3 : 2;
	}
	k += glow > 0.66 ? 2 : (glow > 0.22 ? 1 : 0);
	float fr = 1.0 - abs(dot(NORMAL, VIEW));
	if (fr > 0.82) {
		k = 3;
	}
	ALBEDO = k <= 0 ? dark.rgb : (k == 1 ? mid.rgb : (k == 2 ? lit.rgb : hot.rgb));
}
