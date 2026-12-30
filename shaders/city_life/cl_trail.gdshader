// 涩谷城市生活（CL-02）· 飞机拖的白线 / 彩烟：一条朝着镜头的带子，沿飞机走的大圆往回弯，越往后越宽越淡、边上一团一团的
shader_type spatial;
render_mode unshaded, world_vertex_coords, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform vec3 c = vec3(0.0);
uniform float r = 100.0;
uniform float a = 0.0;             // 飞机现在的角度
uniform float dirn = 1.0;
uniform float len = 200.0;
uniform float gap = 5.0;           // 离机尾多远才开始
uniform float w0 = 0.5;
uniform float w1 = 5.0;
uniform float dense = 0.7;
uniform float lum = 1.0;
uniform vec4 col : source_color = vec4(1.0);
uniform bool srgb_in = true;
varying vec2 v_q;
varying float v_s;
void vertex() {
	float u = VERTEX.z;
	float s = u * len + gap;
	float g = a - dirn * s / r;
	vec3 p = c + vec3(cos(g), 0.0, sin(g)) * r;
	vec3 t = vec3(-sin(g), 0.0, cos(g));
	vec3 side = normalize(cross(t, CAMERA_POSITION_WORLD - p));
	v_q = vec2(VERTEX.x, u);
	v_s = a * r * dirn - s;                        // 沿路线的位置：烟团留在原地，不跟着飞机跑
	VERTEX = p + side * VERTEX.x * mix(w0, w1, sqrt(u));
}
void fragment() {
	float x = abs(v_q.x);
	float n = 0.5 + 0.5 * sin(v_s * 0.21 + v_q.x * 1.7) * sin(v_s * 0.083 + 1.0);
	float e = mix(1.0, 0.55 + 0.45 * n, smoothstep(0.05, 0.4, v_q.y));
	float m = 1.0 - smoothstep(e * 0.35, e, x);
	vec3 k = (srgb_in ? col.rgb : pow(col.rgb, vec3(0.4545))) * lum;
	ALBEDO = k;
	ALPHA = m * dense * smoothstep(0.0, 0.03, v_q.y) * pow(max(1.0 - v_q.y, 0.0), 1.4);
	HB_CAP_GLOW
}
