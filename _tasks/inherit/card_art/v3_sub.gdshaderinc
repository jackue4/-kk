// 学院立体卡 · 立绘：现成的浮雕图把面片真鼓起来，鼓得比旧卡高；背光是本阶的颜色，把轮廓从景里拎出来。
#include "res://shaders/card3d_inc.gdshaderinc"
uniform sampler2D icon_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D relief_tex : filter_linear, repeat_disable;
uniform vec3 rim_col = vec3(0.6, 0.8, 1.0);
uniform vec2 at = vec2(0.0, -0.19);
uniform float sub_s = 1.06;
uniform float bulge = 0.38;
uniform float breathe = 0.0;
void vertex() {
	float h = textureLod(relief_tex, UV, 0.0).b;
	VERTEX.y += h * bulge * depth_k * (1.0 + breathe);
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}
vec4 subject_color(vec2 uv, vec3 view_pos) {
	vec4 c = texture(icon_tex, uv);
	vec4 rl = texture(relief_tex, uv);
	vec2 nxy = rl.rg * 2.0 - 1.0;
	float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.02));
	vec2 sl = nxy / nz * depth_k * (bulge / 0.26);
	vec3 n = normalize(normalize(v_tx) * sl.x + normalize(v_tz) * sl.y + normalize(v_ty));
	vec3 v = normalize(-view_pos);
	float ndl = dot(n, key_dir());
	float ndv = max(dot(n, v), 0.0);
	vec3 col = c.rgb * (0.86 + 0.2 * clamp(ndl, -0.4, 1.0));
	// 背着光的下半边压进本阶的深色一点，和场景是一个光
	col = mix(col, col * mix(rim_col, vec3(1.0), 0.45), smoothstep(0.1, -0.7, ndl) * 0.5);
	float rim = pow(1.0 - ndv, 2.6) * (0.3 + 0.7 * smoothstep(0.1, 0.9, 1.0 - rl.b));
	col += rim_col * rim * 0.5;
	col += card_flow(at + (uv - 0.5) * sub_s, vec2(dot(v, normalize(v_tx)), dot(v, normalize(v_tz))), 0.3) * 0.8;
	col += vec3(1.0, 0.96, 0.9) * hot * 0.3;
	return vec4(col * (1.0 - dim), c.a);
}
