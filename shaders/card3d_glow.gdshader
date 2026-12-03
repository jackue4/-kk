shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
// 立体卡 · 灵丹背后的一团柔光（2026-12-02，scripts/inherit/card3d.gd）：夹在卡面和丹之间，把丹的轮廓从画窗里托出来。
// 只是一团很淡的晕（k 给多少）。第一版还有慢转的光芒、往上走的烟气、卡前面的一层浮尘——
//   用户：「太实了，有点油腻……画面要干净 整洁一点」、「卡片渲染一闪闪的」（浮尘那些小亮点明明灭灭），都拿掉了。

#include "res://shaders/card3d_inc.gdshaderinc"

uniform vec3 col = vec3(1.0, 0.9, 0.6);
uniform float k = 1.0;

void vertex() {
	v_tx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_ty = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_tz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	float d = clamp(length(UV - 0.5) * 2.0, 0.0, 1.0);
	float a = pow(1.0 - d, 2.6) * 0.5;
	ALBEDO = to_out(col * (1.0 - dim) * (1.0 - locked * 0.8));
	ALPHA = clamp(a * k * depth_k * alpha, 0.0, 1.0);
}
