// 雷神「千矛」的雷矛本体（scripts/inherit/leishen_zeus/lz_grand.gd；一张 MultiMesh 画全场的矛）。
// 网格：矛尖在原点、矛身往 +Z、全长 1；UV.x = 离矛尖多远，UV.y = 0 刃 / 0.5 护手 / 1 杆。
// INSTANCE_CUSTOM：r = 凝出来多少（0 无 → 1 全），g = 亮度（平时 0.4，共振 / 出手 1 以上），b = 种子，a = 觉醒（金赤）。
// 不透明：边硬、不用排序、几十支叠着也不糊。墨线由 lzg_spear_ink 那一遍画。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 b_deep : source_color = vec4(0.085, 0.07, 0.52, 1.0);
uniform vec4 b_body : source_color = vec4(0.2, 0.3, 1.0, 1.0);
uniform vec4 b_light : source_color = vec4(0.45, 0.85, 1.0, 1.0);
uniform vec4 g_deep : source_color = vec4(0.56, 0.08, 0.05, 1.0);
uniform vec4 g_body : source_color = vec4(1.0, 0.48, 0.1, 1.0);
uniform vec4 g_light : source_color = vec4(1.0, 0.86, 0.42, 1.0);
uniform float now = 0.0;
varying flat vec4 cd;
varying vec3 ln;

float h1(float n) {
	return fract(sin(n * 127.1 + 3.7) * 43758.5453);
}

void vertex() {
	cd = INSTANCE_CUSTOM;
	ln = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float z = UV.x;
	float edge = (h1(floor(z * 70.0) + cd.b * 91.0) - 0.5) * 0.12;
	float ap = cd.r * 1.14;
	if (z + edge > ap) {
		discard;
	}
	vec3 deep = mix(b_deep.rgb, g_deep.rgb, cd.a);
	vec3 body = mix(b_body.rgb, g_body.rgb, cd.a);
	vec3 light = mix(b_light.rgb, g_light.rgb, cd.a);
	float l = dot(normalize(ln), normalize(vec3(0.35, 0.8, 0.45)));
	float blade = 1.0 - smoothstep(0.28, 0.34, z);
	vec3 col = mix(deep, body, smoothstep(-0.45, -0.4, l));
	col = mix(col, light, smoothstep(0.12, 0.17, l));
	col = mix(col, vec3(1.0), smoothstep(0.72, 0.77, l) * mix(0.25, 0.8, blade));
	// 顺着矛身往矛尖跑的一段段亮
	float run = fract(z * 1.6 + now * 1.7 + cd.b * 7.0);
	float puls = smoothstep(0.72, 0.9, run) * (1.0 - smoothstep(0.94, 1.0, run));
	col = mix(col, vec3(1.0), puls * 0.5);
	// 刃尖白热
	col = mix(col, vec3(1.0), (1.0 - smoothstep(0.0, 0.09, z)) * 0.6);
	// 正在凝出来的那一截白
	col = mix(col, vec3(1.0), (1.0 - smoothstep(0.0, 0.1, ap - z - edge)) * step(cd.r, 0.999));
	// 亮起来先往本色的亮阶走（不是往白走：远处一小支全白就成了纸箭头），只有刃留一点白
	col = mix(col, light, clamp(cd.g - 0.6, 0.0, 0.75) * mix(0.45, 0.8, blade));
	ALBEDO = col * (0.85 + 0.35 * min(cd.g, 1.4));
}
