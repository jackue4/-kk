// VH-01 载具粒子（scripts/vehicle/vh_fx.gd 的环形池，一次绘制）。生出来时把初始状态写进实例数据，之后位置 / 大小 / 溶解全在这里按时刻算，脚本不逐帧更新。
// 实例：原点 = 出生位置；基三列 = 速度 / (起始大小, 结束大小, 阻尼) / (竖直加速度, 拉长, 出生时刻)；COLOR = 染色 + 浓度；CUSTOM = (寿命, 种类, 随机, 地面高 − 出生高)
// 种类：0 轮胎烟 / 尘（两块明暗的云团，边被噪声啃开、越散越碎）  1 火星（沿速度拉长）  2 光晕  3 风丝（世界里不动的细长亮线）
//       4 碎片 / 花瓣（翻着飞的小硬片）  5 回火（喷口噗的一小团火）  6 水珠
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D nz : filter_linear_mipmap, repeat_enable;      // R 软云 G 细胞 B 丝絮 A 细颗粒
uniform float now = 0.0;
uniform float amb = 1.0;            // 白天 1、夜里压暗：烟和碎片不会自己发光
varying float v_u;
varying float v_type;
varying float v_seed;
varying vec4 v_tint;
varying float v_fade;
varying float v_gy;
varying float v_sz;

vec3 enc(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));
#endif
}

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 pa = MODEL_MATRIX[1].xyz;
	vec3 pb = MODEL_MATRIX[2].xyz;
	float life = max(INSTANCE_CUSTOM.x, 0.001);
	float type = floor(INSTANCE_CUSTOM.y + 0.5);
	float seed = INSTANCE_CUSTOM.z;
	float age = now - pb.z;
	float u = age / life;
	v_u = u;
	v_type = type;
	v_seed = seed;
	v_tint = COLOR;
	v_fade = 1.0;
	v_gy = 1.0;
	v_sz = 1.0;
	if (u < 0.0 || u >= 1.0 || INSTANCE_CUSTOM.x < 0.002) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float drag = pa.z;
		float kd = drag > 0.001 ? (1.0 - exp(-drag * age)) / drag : age;
		vec3 wp = p0 + vel * kd + vec3(0.0, 0.5 * pb.x * age * age, 0.0);
		vec3 vn = vel * exp(-drag * age) + vec3(0.0, pb.x * age, 0.0);
		float e = 1.0 - (1.0 - u) * (1.0 - u);
		float sz = mix(pa.x, pa.y, type < 0.5 ? e : u);
		float gy = p0.y + INSTANCE_CUSTOM.w;
		if (type > 0.5 && type < 1.5 && wp.y < gy + 0.03) {
			wp.y = gy + 0.03 + abs(gy + 0.03 - wp.y) * 0.35;      // 火星落地弹一下
		}
		if (type > 3.5 && type < 4.5) {
			wp.y = max(wp.y, gy + 0.06);
			wp.x += sin(age * 4.0 + seed * 40.0) * 0.12;
		}
		vec3 cr = INV_VIEW_MATRIX[0].xyz;
		vec3 cu = INV_VIEW_MATRIX[1].xyz;
		vec3 cp = INV_VIEW_MATRIX[3].xyz;
		vec3 ax = cr;
		vec3 ay = cu;
		float sp = length(vn);
		if (pb.y > 0.001) {
			vec3 vd = type > 2.5 && type < 3.5 ? normalize(vel) : (sp > 0.01 ? vn / sp : cu);
			vec3 side = cross(vd, normalize(cp - wp));
			float sl = length(side);
			side = sl > 0.001 ? side / sl : cr;
			ax = side;
			ay = vd * (type > 2.5 && type < 3.5 ? pb.y / max(sz, 0.001) : 1.0 + pb.y * sp / max(sz, 0.01) * 0.04);
		} else {
			float rot = seed * 6.2832 + (type > 3.5 && type < 4.5 ? 9.0 * (seed - 0.5) : (seed - 0.5) * 1.1) * age;
			float c = cos(rot);
			float s = sin(rot);
			if (type > 3.5 && type < 4.5) {      // 碎片在空间里翻
				vec3 a1 = normalize(vec3(cos(rot * 1.3), sin(rot), cos(rot + 2.0)));
				vec3 a2 = normalize(cross(a1, vec3(s, c, 0.4)));
				ax = a1;
				ay = a2;
			} else {
				ax = cr * c + cu * s;
				ay = -cr * s + cu * c;
			}
		}
		vec3 w = wp + (ax * VERTEX.x + ay * VERTEX.y) * sz;
		float dc = distance(cp, wp);
		v_fade = type < 0.5 ? smoothstep(1.2, 4.5, dc) : smoothstep(0.4, 1.4, dc);
		v_gy = (w.y - gy) / max(sz * 0.35, 0.05);
		v_sz = sz;
		VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec3 col = vec3(0.0);
	float a = 0.0;
	float u = v_u;
	if (v_type < 0.5) {
		vec2 q = p * 0.23 + vec2(v_seed * 7.3, v_seed * 3.1);
		float n1 = texture(nz, q + vec2(0.0, u * 0.05)).r;
		float n2 = texture(nz, q * 2.7 + vec2(u * 0.10, v_seed)).r;
		float n3 = texture(nz, p * 0.8 + vec2(v_seed * 5.0, -u * 0.2)).b;
		float m = 0.86 - r - (0.5 - n1) * 0.52 - (0.5 - n2) * 0.24 - (0.5 - n3) * 0.08 * (0.4 + u) - u * u * 0.50;
		float body = smoothstep(0.0, 0.24 + 0.30 * u, m) * smoothstep(1.0, 0.82, r);
		// 受光：左上亮、右下暗，交界跟着噪声走（不是一圈圆的渐变）
		float lit = dot(p, vec2(-0.45, -0.80)) + (n1 - 0.5) * 1.7 + (n2 - 0.5) * 0.7;      // UV 的 y 朝下
		vec3 c = mix(vec3(0.72, 0.75, 0.87), vec3(0.88, 0.90, 0.97), smoothstep(-0.46, -0.22, lit));
		c = mix(c, vec3(1.0), smoothstep(0.10, 0.24, lit));
		a = body * v_tint.a * (1.0 - u) * smoothstep(0.0, 0.05, u) * v_fade * smoothstep(0.0, 1.0, v_gy);
		col = enc(c * v_tint.rgb * amb) * a;
	} else if (v_type < 1.5) {
		float x = abs(p.x);
		float y = UV.y;                       // 0 = 头
		float w = mix(0.9, 0.12, y);
		float g = smoothstep(w, w * 0.2, x) * smoothstep(0.0, 0.08, y) * (1.0 - y);
		col = enc(mix(v_tint.rgb, vec3(1.0, 0.97, 0.85), smoothstep(0.5, 1.0, g) * (1.0 - u))) * g * (1.0 - u * u) * 1.6;
	} else if (v_type < 2.5) {
		float g = max(exp(-r * r * 4.5) - 0.012, 0.0) * smoothstep(1.0, 0.7, r);
		col = enc(v_tint.rgb) * g * v_tint.a * (1.0 - u) * v_fade;
	} else if (v_type < 3.5) {
		float x = 1.0 - abs(p.x);
		float y = sin(UV.y * 3.1416);
		col = enc(v_tint.rgb) * x * x * y * y * sin(clamp(u, 0.0, 1.0) * 3.1416) * v_tint.a * v_fade;
	} else if (v_type < 4.5) {
		float s = smoothstep(0.0, 0.10, 0.92 - abs(p.x) * (1.2 + 0.5 * p.y) - abs(p.y) * 0.75);
		a = s * smoothstep(1.0, 0.75, u) * v_tint.a * v_fade;
		col = enc(v_tint.rgb * amb * (FRONT_FACING ? 1.0 : 0.78)) * a;
	} else if (v_type < 5.5) {
		float n = texture(nz, p * 0.4 + vec2(v_seed, -now * 1.5)).b;
		float m = 0.95 - r - (0.5 - n) * 1.1 - u * 0.8;
		float g = smoothstep(0.0, 0.25, m);
		col = enc(mix(v_tint.rgb, vec3(1.0, 0.95, 0.80), smoothstep(0.25, 0.6, m))) * g * (1.0 - u) * 1.3;
	} else {
		float g = smoothstep(1.0, 0.6, r);
		a = g * (1.0 - u) * 0.7;
		col = enc(vec3(0.85, 0.95, 1.0) * amb) * a;
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
