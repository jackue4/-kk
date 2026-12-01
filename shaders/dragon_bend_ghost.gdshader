// 神龙灵体（龙魂：平时化龙身后游的小龙、R 召出来的龙；dragon_serpent.gd 的 set_look(aw, ghost > 0)）。
// 半透明 + 边缘菲涅尔光（调色）；前面先有一遍只写深度的 dragon_bend_depth（material_override），
// 这一遍是它的 next_pass、render_priority 高一级：只画最靠前的那层面，龙身自己前后叠不会乱成一团。
// 不读屏幕、不现算噪声；颜色 uniform 都是 source_color。
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;

#include "res://shaders/dragon_bend.gdshaderinc"

uniform sampler2D tex_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tex_emis : source_color, filter_linear_mipmap, repeat_disable;
uniform float aw = 0.0;
uniform vec3 aw_hi : source_color = vec3(1.0, 0.8, 0.34);
uniform vec3 aw_lo : source_color = vec3(0.62, 0.07, 0.05);
uniform vec3 spirit : source_color = vec3(0.42, 0.85, 1.0);     // 灵体主色（平时苍青 / 觉醒金）
uniform vec3 rim_col : source_color = vec3(0.75, 0.97, 1.0);
uniform float ghost = 0.35;        // 0 近实体 … 1 只剩一层光
uniform float alpha = 1.0;         // 渐显 / 渐隐
uniform float glow = 1.6;          // 整体亮度（Forward+ 里会带出泛光）
uniform vec2 near_fade = vec2(3.0, 6.0);   // 离镜头这么近（米）就淡掉：摆尾 / 龙卷的龙魂从镜头前绕过时别糊满屏（深度底那遍同样丢掉）

void vertex() {
	vec3 sm = TANGENT;
	vec3 n = NORMAL;
	VERTEX = bend_vertex(VERTEX, UV2, TIME, n, sm);
	NORMAL = n;
}

void fragment() {
	vec3 base = texture(tex_albedo, UV).rgb;
	vec3 em = texture(tex_emis, UV).rgb;
	base = mix(base, aw_tint(base, aw_hi, aw_lo), aw);
	float lum = dot(base, vec3(0.3, 0.59, 0.11));
	float nv = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fr = pow(1.0 - nv, 2.0);
	// 灵体身子：原花纹淡淡透出来，整体压成饱和的主色（亮地面上也读得出，不是一团白：
	// 半透明是在线性空间里混的，白地面的亮度会把浅色冲没，所以身子要深一点、透明度别太低）
	vec3 body = mix(base * 0.8, spirit * (0.22 + 0.45 * lum), clamp(0.62 + ghost * 0.3, 0.0, 0.92));
	body += em * spirit * (0.9 + 0.8 * ghost) * glow * 0.6;
	// 边缘：里圈亮（发光），最外一圈压深（白地面上靠这圈勾出轮廓）
	float edge = smoothstep(0.45, 0.88, 1.0 - nv);
	vec3 rim = mix(rim_col * (0.9 + 0.5 * glow), spirit * 0.22, smoothstep(0.78, 0.97, 1.0 - nv));
	vec3 col = mix(body, rim, edge);
	ALBEDO = col;
	float a = mix(0.97, 0.24, pow(clamp(ghost, 0.0, 1.0), 2.0)) + edge * (0.3 + 0.3 * ghost);
	ALPHA = clamp(a, 0.0, 1.0) * alpha * smoothstep(near_fade.x, near_fade.y, length(VERTEX));
}
