// NovaComic 命中爆花（nvc.gd burst）：朝镜头的一张面片，漫画的锯齿「砰」—— 长短不一的尖刺围一圈，纯白平涂 + 淡紫的赛璐璐阴影面 +
// 一圈青描边；外形一拍二地换；k 0 → 1：头两格弹出来、中间撑着、最后尖刺收成细针再碎成方格。ink > 0 中心压一颗墨星。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float t = 0.0;
uniform float k = 0.0;
uniform float seed = 0.0;
uniform float spikes = 11.0;
uniform float ink = 1.0;
uniform float roll = 0.0;
uniform float pull = 0.0;           // 往镜头拉近这么多米再画（命中的花要压在人前面；负 = 推到后面）
uniform vec2 squash = vec2(1.0, 1.0);
uniform vec3 fan_w = vec3(0.0);     // 世界方向：尖刺往这边长、反方向短（零 = 四面一样）；长度 = 偏多少（0~1）
uniform float hold = 0.0;           // 1 = 一直撑着（蓄力的气焰）：不弹出、不收尾，只一拍二地换形

varying vec2 v_fan;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec2 v = nc_rot(VERTEX.xy * squash, roll);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * s;
	wp += normalize(INV_VIEW_MATRIX[3].xyz - c) * pull;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_fan = nc_rot(vec2(dot(fan_w, INV_VIEW_MATRIX[0].xyz), dot(fan_w, INV_VIEW_MATRIX[1].xyz)), -roll);
}

// 一圈尖刺的边在这个方向上有多远（0~1）
float spike_r(float ang, float n, float sd, float base, float sharp) {
	float a = ang / TAU * n;
	float i = floor(a);
	float f = fract(a);
	float len = mix(0.42, 1.0, nc_hash(mod(i, n) + sd));
	float skew = mix(0.35, 0.65, nc_hash(mod(i, n) * 1.7 + sd + 5.0));
	float tri = f < skew ? f / skew : (1.0 - f) / (1.0 - skew);
	return base + (len - base) * pow(tri, sharp);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x) + PI;
	float sd = seed * 17.0 + floor(t * fps * 0.5) * 3.0;
	float pop = mix(min(0.5 + k * 7.0, 1.0), 1.0, hold);
	float end = smoothstep(0.55, 1.0, k) * (1.0 - hold);
	float sharp = mix(1.5, 6.0, end);
	float base = mix(0.30, 0.05, end);
	float edge = max(spike_r(ang, spikes, sd, base, sharp), spike_r(ang + 0.4, spikes * 2.0 + 3.0, sd + 9.0, base, sharp * 1.3) * 0.62);
	float fl = length(v_fan);
	edge *= pop * 0.94 * clamp(1.0 + dot(p / max(r, 0.001), v_fan), 0.16, 2.0) / (1.0 + fl);
	float body = 1.0 - nc_cut(r, edge, 0.008);
	float line = (1.0 - nc_cut(r, edge + 0.035, 0.008)) * (1.0 - body);
	// 阴影面：里面再套一圈小的、歪一点的尖刺
	vec2 p2 = p - vec2(0.05, -0.07);
	float e2 = spike_r(atan(p2.y, p2.x) + PI + 0.9, spikes * 0.7, sd + 21.0, base * 0.8, 1.3) * pop * 0.56;
	float shade = (1.0 - nc_cut(length(p2), e2, 0.008)) * (1.0 - end);
	float e3 = e2 * 0.5;
	float coreb = 1.0 - nc_cut(length(p2), e3, 0.008);
	vec3 col = c_white.rgb;
	col = mix(col, c_shade.rgb, shade);
	col = mix(col, c_light.rgb, shade * nc_cut(nc_hash(floor(ang / TAU * spikes * 0.7) + sd), 0.6, 0.01));
	col = mix(col, c_white.rgb, coreb);
	float a = body;
	col = mix(c_light.rgb, col, body);
	a = max(a, line * (1.0 - end));
	// 中心墨星
	float sv = nc_star4(nc_rot(p, 0.2 * (nc_hash(sd) - 0.5)), vec2(0.34, 0.2) * ink * pop);
	float star = (1.0 - nc_cut(sv, 1.0, 0.03)) * step(0.01, ink) * (1.0 - end);
	col = mix(col, c_ink.rgb, star);
	// 收尾：碎成方格
	vec2 cg = p * 13.0;
	float dv = nc_hash2(floor(cg) + seed * 31.0);
	float gone = step(dv, end * 1.3 - 0.2);
	vec2 cf = abs(fract(cg) - 0.5);
	float pre = step(dv, end * 1.3 - 0.05) * (1.0 - gone);
	col = mix(col, c_ink.rgb, pre * step(0.02, end));
	a *= (1.0 - gone) * mix(1.0, step(max(cf.x, cf.y), 0.36), pre);
	// 光晕：一圈蓝
	vec3 add = c_body.rgb * exp(-max(r - edge, 0.0) * 9.0) * 0.5 * (1.0 - end) * (1.0 - smoothstep(0.8, 1.0, r));
	ALBEDO = col * a + add * (1.0 - a);
	ALPHA = a;
}
