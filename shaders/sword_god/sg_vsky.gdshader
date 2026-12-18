// 虚空的天球（跟着镜头走的大球，画在最里面）
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_opaque;
#include "res://shaders/sword_god/sg_void_inc.gdshaderinc"
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { ALBEDO = vd_out(void_sky(normalize(wp - CAMERA_POSITION_WORLD), 1.0)); }
