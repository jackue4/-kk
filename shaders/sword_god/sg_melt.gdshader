// 空间消融：从 hub 往外推的一圈，圈里的城市一块块被吃掉、露出底下的虚空；圈外先爬出发光的裂纹。贴主镜头的全屏面片，只读深度（网页档也能用）。
// front 走到头 = 整个画面都是虚空函数算的 → 这时把城市藏掉、换上天球和水面，画面一模一样。倒着走 = 城市长回来。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/sword_god/sg_void_inc.gdshaderinc"
uniform sampler2D dep : hint_depth_texture, filter_nearest;
uniform vec3 hub = vec3(0.0);
uniform float front = 0.0;
uniform vec4 keep_a = vec4(0.0);      // 主角 / Boss：脚底 xyz + 半径。他们身上的像素不吃
uniform vec4 keep_b = vec4(0.0);

void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }

float mh(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5); }
bool keep(vec3 w, vec4 k) {
	vec3 d = w - k.xyz;
	return k.w > 0.0 && length(d.xz) < k.w && d.y > 0.06 && d.y < k.w * 3.2;
}

void fragment() {
	if (abs(distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD) - 1.0) > 0.02) { discard; }
	float dz = texture(dep, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, dz) * 2.0 - 1.0;
	bool sky = dz >= 0.999999;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, dz);
	bool sky = dz <= 0.0000001;
#endif
	vec4 vf = INV_PROJECTION_MATRIX * vec4(ndc.xy, 0.5, 1.0);
	vec3 rd = normalize((INV_VIEW_MATRIX * vec4(vf.xyz / vf.w, 0.0)).xyz);
	vec3 cp = CAMERA_POSITION_WORLD;
	float dist;
	float n;
	float blk;
	if (sky) {
		float th = acos(clamp(dot(rd, gate), -1.0, 1.0));
		vec2 sv = rd.xz / (abs(rd.y) + 0.4);
		n = texture(nz_a, sv * 0.5).r * 0.6 + texture(nz_b, sv * 1.3).b * 0.4;
		blk = n;
		dist = 130.0 + 300.0 * th;
	} else {
		vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
		if (keep(w, keep_a) || keep(w, keep_b)) { discard; }
		dist = length((w - hub) * vec3(1.0, 0.75, 1.0));
		// 远处的楼最晚跟同方向的天一起化：网页档深度精度不够，远处算出来的位置会飞到天边，一直吃不到
		dist = min(dist, 130.0 + 300.0 * acos(clamp(dot(rd, gate), -1.0, 1.0)));
		float cs = dist < 130.0 ? 1.6 : 5.0;
		blk = mh(floor(w / cs) + 0.5);
		n = texture(nz_a, w.xz * 0.021 + w.y * vec2(0.013, 0.017)).r * 0.6 + texture(nz_b, w.zx * 0.06 + w.y * vec2(0.05, 0.031)).b * 0.4;
	}
	float soft = 5.0 + front * 0.10;
	float d = dist + (n - 0.5) * soft * 2.6 + (blk - 0.5) * soft * 0.9 - front;      // < 0 = 已经化没了
	vec3 hot = vd_mood(vec3(1.0, 0.92, 1.0));
	vec3 mag = vd_mood(vec3(0.88, 0.34, 1.0));
	vec3 vio = vd_mood(vec3(0.40, 0.20, 1.0));
	if (d < 0.0) {
		vec3 c;
		float tf = rd.y < -0.0005 ? (floor_y - cp.y) / rd.y : -1.0;
		if (tf > 0.0) { c = void_floor(cp + rd * tf, rd, cp); } else { c = void_sky(rd, 1.0); }
		c = vd_out(c);
		float e = exp(d * 5.0 / soft);
		c += hot * e * e * 1.2 + mag * e * 0.8;
		ALBEDO = c;
		ALPHA = 1.0;
	} else {
		// 还没化到的：边上烧白，往外一段爬着发光的裂纹，颜色先发紫
		float u = d / soft;
		float e = exp(-u * 4.5);
		float vein = 1.0 - abs(2.0 * n - 1.0) * 5.0;
		float ck = smoothstep(0.35, 1.0, vein) * exp(-u * 0.75);
		float pre = exp(-u * 0.9);
		float live = smoothstep(0.0, 12.0, front);
		vec3 c = hot * e * 1.1 + mag * (ck * 0.85 + e * 0.6) + vio * pre * 0.26;
		ALBEDO = c * live;
		ALPHA = clamp(e * 0.9 + ck * 0.5 + pre * 0.34, 0.0, 1.0) * live;
	}
}
