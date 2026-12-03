shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 立体卡 · 灵丹投在卡面上的影（2026-12-02，scripts/inherit/card3d.gd）：贴着卡面的一张面片，取浮雕图里抹开的轮廓（A），
//   顺着主灯的方向错开——丹浮得越高影子离得越远，卡一转影子跟着挪（这是「它真的浮在卡面上」最直接的证据）。
// rect = 这张面片在卡面上的位置（xy = 中心、zw = 宽高，卡宽 = 1）；sub = 灵丹那张面片的（xy 中心、z 边长）；lift = 丹离卡面多高。

#include "res://shaders/card3d_inc.gdshaderinc"

uniform sampler2D relief_tex : filter_linear, repeat_disable;
uniform vec4 rect = vec4(0.0, -0.2, 1.3, 1.3);
uniform vec3 sub = vec3(0.0, -0.2, 1.06);
uniform float lift = 0.14;
uniform float k = 0.5;

void vertex() {
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	vec2 q = rect.xy + (UV - 0.5) * rect.zw;
	vec3 l = key_dir();
	vec3 lt = vec3(dot(l, normalize(v_tx)), dot(l, normalize(v_tz)), dot(l, normalize(v_ty)));
	vec2 off = lt.xy / max(lt.z, 0.35) * lift * depth_k;
	vec2 uv = (q + off - sub.xy) / sub.z + 0.5;
	float a = texture(relief_tex, uv).a * step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	// 只落在卡上（不飘到卡外面去）
	float so = sd_rbox(q, vec2(0.5, 0.75), 0.06);
	ALBEDO = to_out(vec3(0.02, 0.012, 0.03));
	ALPHA = a * a * k * (0.35 + 0.65 * depth_k) * (1.0 - smoothstep(-0.01, 0.0, so)) * alpha;
}
