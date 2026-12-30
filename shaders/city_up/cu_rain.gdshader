shader_type spatial;
// CU-01 雨夜 · 雨丝：一张 MultiMesh（每根雨丝一个实例），位置全在顶点着色器里按时间算、绕着镜头循环（同花瓣的做法），
// 镜头飞多快雨都在身边。细长条、沿下落方向拉长、只绕竖轴朝向镜头；远处按距离加宽到至少约 1 像素，免得闪。
// 不写深度（描边按深度描，写了每根雨丝都会被描黑）、不吃光、没有反射。
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"

#include "res://shaders/city_up/hb_rain.gdshaderinc"
uniform float amount = 1.0;                 // 0~1：雨多大（按比例隐藏实例，也压透明度）
uniform vec3 box = vec3(36.0, 26.0, 36.0);  // 镜头周围这么大的一块盒子里循环
uniform vec3 fall = vec3(1.6, -16.0, 0.9);  // 下落速度（米 / 秒，带一点风）
uniform float len = 0.85;                   // 雨丝长（米）
uniform float wid = 0.016;                  // 雨丝宽（米）
uniform vec3 col = vec3(0.70, 0.86, 1.0);
uniform float alpha = 0.34;
varying float v_a;

float rh(float n) { return fract(sin(n * 91.3458) * 47453.5453); }

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 rnd = vec3(rh(id + 0.13), rh(id + 7.31), rh(id + 13.7));
	float sp = mix(0.85, 1.15, rh(id + 3.3));
	vec3 p = rnd * box + fall * sp * TIME;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 rel = mod(p - cam, box) - box * 0.5;
	vec3 e = abs(rel) / (box * 0.5);
	float edge = 1.0 - smoothstep(0.7, 1.0, max(e.x, max(e.y, e.z)));
	float d = length(rel);
	edge *= smoothstep(0.8, 2.2, d);                       // 贴脸的不画
	edge *= step(rh(id + 29.1), amount);                   // 雨小的时候少画一些
	vec2 cell=(cam.xz+rel.xz)/HB_RAIN_STEP;
	float exposed=hb_rain_at(floor(cell+.5));
	edge*=hb_rain_valid(cell)*smoothstep(.16,.504,cam.y+rel.y-exposed);
	vec3 dir = normalize(fall);
	vec3 side = normalize(cross(dir, normalize(rel + vec3(0.0001))));
	float w = max(wid, d * 0.0016);
	vec3 wp = cam + rel + dir * (VERTEX.y * len * sp) + side * (VERTEX.x * w);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	v_a = edge * mix(0.55, 1.0, rh(id + 41.0)) * (wid / w * 0.6 + 0.4);
	if (edge<=.001) { POSITION=vec4(2.,2.,2.,1.); }
}

void fragment() {
	// 头淡尾淡，中间一条亮芯
	float t = UV.y;
	float a = smoothstep(0.0, 0.35, t) * (1.0-smoothstep(0.75,1.0,t));
	float core = 1.0 - abs(UV.x - 0.5) * 2.0;
	ALBEDO = col;
	ALPHA = v_a * a * mix(0.5, 1.0, core) * alpha * clamp(amount * 1.5, 0.0, 1.0);
	HB_CAP_GLOW
}
