// NovaComic 粒子（nvc.gd 的 MultiMesh 环形池，不在 CPU 上逐帧更新）。
// 实例数据：原点 = 出生位置；基的三列 = 速度 / (起始大小, 结束大小, 阻尼) / (竖直加速度, 自转, 出生时刻)；
//           COLOR = 染色；CUSTOM = (寿命, 种类, 随机种子, 0)。（出生时刻放在变换里：网页档的 COLOR / CUSTOM 是半精度）
// 种类：0 墨方块（翻滚的小方块，亮一个面 = 假立方体）  1 速度线（沿速度拉长的白细线）  2 小四角星（一拍二地闪）
//       3 墨点（圆点）  4 像素（不转的平方块，消融掉下来的那种，最后缩没）
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/nova_fx/nvc_inc.gdshaderinc"

uniform float now = 0.0;

varying float v_u;
varying float v_type;
varying float v_seed;
varying vec3 v_tint;

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 pa = MODEL_MATRIX[1].xyz;
	vec3 pb = MODEL_MATRIX[2].xyz;
	float life = max(INSTANCE_CUSTOM.x, 0.001);
	float type = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.z;
	float age = now - pb.z;
	float u = age / life;
	v_u = u;
	v_type = type;
	v_seed = seed;
	v_tint = COLOR.rgb;
	if (u < 0.0 || u >= 1.0 || life < 0.002) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float drag = pa.z;
		float kd = drag > 0.001 ? (1.0 - exp(-drag * age)) / drag : age;
		vec3 wp = p0 + vel * kd + vec3(0.0, 0.5 * pb.x * age * age, 0.0);
		vec3 vnow = vel * exp(-drag * age) + vec3(0.0, pb.x * age, 0.0);
		float sz = mix(pa.x, pa.y, u);
		vec3 ax = INV_VIEW_MATRIX[0].xyz;
		vec3 ay = INV_VIEW_MATRIX[1].xyz;
		vec3 cam_p = INV_VIEW_MATRIX[3].xyz;
		vec2 v = VERTEX.xy;
		if (type > 0.5 && type < 1.5) {
			float sp = length(vnow);
			vec3 vd = sp > 0.01 ? vnow / sp : ay;
			vec3 side = cross(vd, normalize(cam_p - wp));
			float sl = length(side);
			ax = vd;
			ay = sl > 0.001 ? side / sl : ay;
			v = vec2(v.x * (4.0 + sp * 0.35), v.y * 0.22);
		} else if (type < 0.5 || (type > 2.5 && type < 3.5)) {
			// 墨方块：一拍二地转
			float ang = seed * 40.0 + floor(age * fps * 0.5) * pb.y * 0.9;
			v = nc_rot(v, ang);
		}
		wp += (ax * v.x + ay * v.y) * sz;
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 col = v_tint;
	float a = 0.0;
	vec3 add = vec3(0.0);
	if (v_type < 0.5) {
		// 假立方体：墨的正面 + 顶上 / 侧面各一条亮面
		float m = max(abs(p.x), abs(p.y));
		a = step(m, 0.8) * step(v_u, 0.86 + v_seed * 0.12);
		float top = step(0.42, p.y) * step(p.x, p.y);
		float side = step(0.42, p.x) * step(p.y, p.x);
		col = mix(c_ink.rgb, c_deep.rgb, side);
		col = mix(col, c_body.rgb * 0.8 + c_light.rgb * 0.2, top);
		col *= mix(vec3(1.0), v_tint, 0.6);
	} else if (v_type < 1.5) {
		float tap = 1.0 - abs(p.x);
		a = step(abs(p.y), tap * tap) * step(v_u, 0.9);
		col = mix(c_light.rgb, c_white.rgb, step(abs(p.y), tap * tap * 0.5)) * v_tint;
	} else if (v_type < 2.5) {
		float tw = 0.55 + 0.45 * nc_hash(floor(v_u * 9.0) + v_seed * 13.0);
		float sz = tw * (1.0 - smoothstep(0.6, 1.0, v_u));
		float sv = nc_star4(p, vec2(0.95, 0.7) * sz);
		a = 1.0 - nc_cut(sv, 1.0, 0.05);
		col = mix(c_light.rgb, c_white.rgb, 1.0 - nc_cut(sv, 0.7, 0.05)) * v_tint;
		add = c_body.rgb * exp(-length(p) * 4.0) * 0.5 * sz * (1.0 - smoothstep(0.7, 1.0, length(p)));
	} else if (v_type < 3.5) {
		a = (1.0 - nc_cut(length(p), 0.7, 0.04)) * step(v_u, 0.9);
		col = c_ink.rgb;
	} else {
		float m = max(abs(p.x), abs(p.y));
		a = step(m, 0.85 * (1.0 - smoothstep(0.5, 1.0, v_u)));
	}
	ALBEDO = col * a + add * (1.0 - a);
	ALPHA = a;
}
