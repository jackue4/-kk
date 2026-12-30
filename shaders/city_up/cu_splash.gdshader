shader_type spatial;
// CU-01 雨夜 · 溅点对齐局部地形、桥面和楼顶，雨圈在一个周期内停留在自己的世界坐标。
// 每个实例 0.55 秒一轮、换位置再来。只画一圈细环 + 中间一个小白点，不做反射、不压暗地面（压暗在地面材质 pave_dim 里）。
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"

uniform float amount = 1.0;
#include "res://shaders/city_up/hb_rain.gdshaderinc"
uniform float radius = 14.0;               // 镜头周围多大一圈
uniform vec3 col = vec3(0.80, 0.90, 1.0);
uniform float alpha = 0.36;
varying float v_t;
varying float v_a;

float sh(float n) { return fract(sin(n * 78.233) * 43758.5453); }

void vertex() {
	float id = float(INSTANCE_ID);
	float per = mix(0.45, 0.7, sh(id + 1.3));
	float ph = TIME / per + sh(id + 5.1);
	float cyc = floor(ph);
	v_t = fract(ph);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	// Tile in world space. The splashes stay fixed to the pavement as
	// the player walks and are already transparent when wrapping around.
	vec2 seed=vec2(sh(id*1.7+cyc*3.13),sh(id*2.9+cyc*7.77));
	vec2 rel=mod(seed*2.*radius-cam.xz+radius,vec2(2.*radius))-radius;
	float r=length(rel);
	vec2 pos=cam.xz+rel;
	vec2 cell=pos/HB_RAIN_STEP;
	float surface=hb_roof(cell);
	vec3 c=vec3(pos.x,surface+.037,pos.y);
	float sz = mix(0.12, 0.30, sh(id + 9.0)) * (0.3 + v_t);
	vec3 wp = c + vec3(VERTEX.x, 0.0, VERTEX.y) * sz * 2.0;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	v_a=step(sh(id+17.),amount)*(1.-smoothstep(.6,1.,r/radius));
	v_a*=hb_rain_valid(cell)*step(surface,cam.y-.035);
	if (v_a<=.001) { POSITION=vec4(2.,2.,2.,1.); }
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float ring = 1.0 - smoothstep(0.0, 0.16, abs(d - 0.78));
	float dot_ = (1.0 - smoothstep(0.0, 0.22, d)) * (1.0 - smoothstep(0.0, 0.25, v_t));
	float fade = 1.0 - v_t;
	ALBEDO = col;
	ALPHA = v_a * (ring * fade * fade + dot_) * alpha;
	HB_CAP_GLOW
}
