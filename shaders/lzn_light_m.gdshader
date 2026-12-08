// lzn_light 的「参数写在材质上」版本（2026-12-08）：网页版（兼容渲染器）里逐实例参数（instance uniform）会串位 ——
// 雷矛飞一趟 / 旁边出过别的光效之后，肩后那根矛的几件就再也画不出来。常驻的矛身各件在兼容渲染器上改用这一份，每件一张材质。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#define LZN_MATP
#include "res://shaders/lzn_light_body.gdshaderinc"
