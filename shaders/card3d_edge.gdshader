shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 立体卡 · 侧边（2026-12-02，scripts/inherit/card3d.gd）：沿卡的轮廓拉出来的一圈厚度（真的网格），
//   金线的颜色压暗一半、哑光。卡侧过去时看得见厚度。UV.y 0 = 贴正面那一侧，1 = 贴背面（往背面略深一点）。
// 半透明画、快要正对着人的时候淡掉：卡正着轻轻摆时，这一圈在屏幕上比一个像素还窄，
//   不淡掉的话卡边上的像素一帧有它一帧没它（量出来 75 → 10 → 75 地跳），就是「一闪一闪」的一处来源。

#include "res://shaders/card3d_inc.gdshaderinc"

void vertex() {
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(-VERTEX);
	vec3 c = card_shade(metal_col * (0.56 - 0.16 * UV.y), 0.0, n, v);
	ALBEDO = to_out(card_finish(c));
	ALPHA = smoothstep(0.04, 0.2, dot(n, v)) * alpha;
}
