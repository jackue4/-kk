// NovaFx 粒子（scripts/nova_fx/nv.gd 的 MultiMesh 环形池）。粒子不在 CPU 上逐帧更新：生出来的时候把初始状态写进实例数据，
// 位置 / 大小 / 溶解全在这里按「现在 − 出生时刻」解析算出来（阻尼 + 重力 / 浮力）。
// 实例数据：原点 = 出生位置；基的三列 = 速度 / (起始大小, 结束大小, 阻尼) / (竖直加速度, 拉长, 出生时刻)；
//           COLOR = 染色 rgb + 温度 a；CUSTOM = (寿命, 种类, 随机种子, 自转)。
//           （出生时刻放在变换里：网页档的实例 COLOR / CUSTOM 是半精度浮点，存时间会一格一格跳）
// 种类：0 光晕（纯加色软团）  1 火星（沿速度拉长的亮线）  2 火团（噪声侵蚀的实心火，色阶渐变）  3 烟（墨色，底下被火映亮）
//       4 碎片（翻滚的硬边三角 / 菱形，熔融 → 冷却）  5 星闪（十字星芒，会闪）  6 余烬（小亮点，飘、抖、忽明忽暗）
//       7 火舌（沿速度拉长的火，喷流 / 拖尾的主体）
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "res://shaders/nova_fx/nv_inc.gdshaderinc"

uniform float now = 0.0;

varying float v_u;
varying float v_type;
varying float v_seed;
varying float v_heat;
varying vec3 v_tint;
varying float v_len;
varying float v_near;

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 pa = MODEL_MATRIX[1].xyz;
	vec3 pb = MODEL_MATRIX[2].xyz;
	float t0 = pb.z;
	float life = max(INSTANCE_CUSTOM.x, 0.001);
	float type = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.z;
	float spin = INSTANCE_CUSTOM.w;
	float age = now - t0;
	float u = age / life;
	v_u = u;
	v_type = type;
	v_seed = seed;
	v_heat = COLOR.a;
	v_tint = COLOR.rgb;
	v_len = 1.0;
	v_near = 1.0;
	if (u < 0.0 || u >= 1.0 || life < 0.002) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float drag = pa.z;
		float kd = drag > 0.001 ? (1.0 - exp(-drag * age)) / drag : age;
		vec3 wp = p0 + vel * kd + vec3(0.0, 0.5 * pb.x * age * age, 0.0);
		vec3 vnow = vel * exp(-drag * age) + vec3(0.0, pb.x * age, 0.0);
		float sz;
		if (type > 0.5 && type < 1.5) {
			sz = mix(pa.x, pa.y, u);
		} else {
			float e = 1.0 - nv_sq(1.0 - u);
			sz = mix(pa.x, pa.y, e);
		}
		// 余烬：左右晃着往上飘
		if (type > 5.5 && type < 6.5) {
			wp.x += sin(age * 3.1 + seed * 40.0) * 0.35 * sz * 4.0 * u;
			wp.z += cos(age * 2.7 + seed * 23.0) * 0.35 * sz * 4.0 * u;
		}
		vec3 cam_r = INV_VIEW_MATRIX[0].xyz;
		vec3 cam_u = INV_VIEW_MATRIX[1].xyz;
		vec3 cam_p = INV_VIEW_MATRIX[3].xyz;
		vec3 ax = cam_r;
		vec3 ay = cam_u;
		float lx = 1.0;
		float ly = 1.0;
		float stretch = pb.y;
		float sp = length(vnow);
		if (stretch > 0.001 && sp > 0.01) {
			// 沿速度方向的公告板：长轴 = 速度方向，短轴 = 垂直于视线
			vec3 vd = vnow / sp;
			vec3 to_cam = normalize(cam_p - wp);
			vec3 side = cross(vd, to_cam);
			float sl = length(side);
			side = sl > 0.001 ? side / sl : cam_r;
			ay = vd;
			ax = side;
			ly = 1.0 + stretch * sp / max(sz, 0.01) * 0.05;
			// 正对着镜头飞过来的时候别拉成一根针
			ly = mix(1.0, ly, clamp(sl * 1.6, 0.0, 1.0));
			v_len = ly;
		} else {
			float rot = seed * 6.2832 + spin * age;
			float c = cos(rot);
			float s = sin(rot);
			ax = cam_r * c + cam_u * s;
			ay = -cam_r * s + cam_u * c;
		}
		if (type < 0.5 || (type > 1.5 && type < 3.5) || type > 6.5) {
			v_near = smoothstep(1.5 + sz * 0.15, 4.0 + sz * 0.6, length(cam_p - wp));
		}
		vec2 q = VERTEX.xy;
		// 碎片：绕自己的轴翻（压扁一个方向）
		if (type > 3.5 && type < 4.5) {
			lx = cos(age * (5.0 + seed * 9.0) + seed * 17.0);
		}
		// 拉长的公告板头朝前：往后拖
		float back = (ly - 1.0) * 0.5;
		wp += ax * q.x * sz * lx + ay * (q.y * ly - back) * sz;
		VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r = length(p);
	float u = v_u;
	float sd = v_seed;
	vec3 col = vec3(0.0);
	float a = 0.0;
	if (v_type < 0.5) {
		// ---- 光晕 ----
		float g = exp(-r * r * 4.5) - 0.011;
		float k = (1.0 - u) * (1.0 - u) * smoothstep(0.0, 0.08, u);
		col = v_tint * max(g, 0.0) * k * v_heat;
		col += v_tint * max(exp(-r * r * 22.0) - 0.01, 0.0) * k * v_heat * 0.6;
	} else if (v_type < 1.5) {
		// ---- 火星：细亮线，头亮尾淡 ----
		float along = p.y * 0.5 + 0.5;                     // 0 尾 → 1 头
		float wd = abs(p.x);
		float taper = smoothstep(0.0, 0.75, along) * (1.0 - smoothstep(0.86, 1.0, along));
		float core = exp(-wd * wd * 26.0) * taper;
		float halo = exp(-wd * wd * 5.0) * taper * 0.35;
		float fl = 0.72 + 0.28 * sin(now * 31.0 + sd * 90.0);
		float k = (1.0 - u * u) * fl;
		vec3 hot = mix(c_hot.rgb, c_core.rgb, v_heat * (1.0 - u));
		col = (hot * core * 1.35 + c_body.rgb * halo) * v_tint * k;
		a = core * 0.55 * k;
	} else if (v_type < 2.5 || v_type > 6.5) {
		// ---- 火团 / 火舌 ----
		bool tongue = v_type > 6.5;
		vec2 q = p;
		float m;
		vec2 nuv;
		if (tongue) {
			// 头圆、往后收尖；越长的越细
			float along = p.y * 0.5 + 0.5;
			float wdt = mix(0.16, 0.92, smoothstep(0.0, 0.8, along)) * (1.0 - 0.45 * smoothstep(0.82, 1.0, along));
			m = 1.0 - abs(p.x) / wdt;
			m = min(m, (1.0 - along) * 5.0 + 0.2);
			m = min(m, along * 3.2);
			nuv = vec2(p.x * 0.34 + sd * 7.3, p.y * 0.34 * max(v_len * 0.28, 1.0) - now * 1.5 + sd * 3.1);
		} else {
			m = 1.0 - r;
			nuv = nv_rot(p, sd * 6.28) * 0.36 + vec2(sd * 9.1, sd * 5.7 - u * 0.5);
		}
		// 两层噪声：火舌纹（大形，往上翻）+ 细胞（鼓包）；再用细颗粒搅边
		float n1 = texture(nz_b, nuv).g;
		float n2 = texture(nz_a, nuv * 1.7 + vec2(0.31, -u * 0.35)).g;
		float n3 = texture(nz_a, nuv * 3.1 + vec2(now * 0.05, 0.0)).a;
		float n = n1 * 0.55 + n2 * 0.33 + n3 * 0.12;
		float shape = m * 1.15 + (n - 0.5) * 0.95;
		// 溶解：年轻时几乎满，越老阈值越高（从边上、从噪声暗处先烧穿）
		float th = mix(0.10, 1.02, pow(u, 1.25));
		float body = smoothstep(th, th + 0.05, shape);
		// 温度：离溶解线越远越烫；年轻 + heat 高 → 白芯大
		float x = (shape - th) * 1.25 + (v_heat - 0.35) * (1.0 - u * 0.85) + 0.05;
		x = clamp(x, 0.0, 1.0);
		vec3 fc = nv_ramp(x);
		// 快烧完的那一截发暗发红（余烬色），不是直接没了
		fc = mix(fc, mix(c_deep.rgb, c_dark.rgb, 0.45), smoothstep(0.55, 1.0, u) * (1.0 - x) * 0.8);
		// 溶解线上一道亮边
		float rim = smoothstep(th, th + 0.03, shape) * (1.0 - smoothstep(th + 0.03, th + 0.11, shape));
		fc += c_hot.rgb * rim * 0.55 * (1.0 - u);
		col = fc * v_tint * body;
		a = body * mix(0.96, 0.78, u);
		// 外面一圈软光晕（加色）
		float halo = max(exp(-r * r * 2.6) - 0.075, 0.0) * (1.0 - u) * (1.0 - u) * (0.25 + 0.5 * v_heat);
		col += c_body.rgb * v_tint * halo * (1.0 - body) * 0.9;
	} else if (v_type < 3.5) {
		// ---- 烟：墨色团，靠下的一侧被火映成暗红 ----
		vec2 nuv = nv_rot(p, sd * 6.28) * 0.3 + vec2(sd * 4.3, sd * 8.9 + u * 0.3);
		float n1 = texture(nz_a, nuv).r;
		float n2 = texture(nz_a, nuv * 2.3).g;
		float n = n1 * 0.6 + n2 * 0.4;
		float shape = (1.0 - r) * 1.1 + (n - 0.5) * 0.9;
		float th = mix(0.18, 1.0, pow(u, 1.4));
		float body = smoothstep(th, th + 0.09, shape);
		float lit = clamp(0.5 - p.y * 0.6 + (n2 - 0.5) * 0.5, 0.0, 1.0) * (1.0 - u) * v_heat;
		vec3 sc = mix(c_dark.rgb * 0.30, c_dark.rgb * 0.85 + vec3(0.02, 0.012, 0.04), smoothstep(0.3, 0.8, n1));
		sc = mix(sc, c_deep.rgb * 0.7, smoothstep(0.45, 1.0, lit) * 0.6);
		sc = mix(sc, c_body.rgb, smoothstep(0.85, 1.0, lit) * 0.5);
		a = body * mix(0.86, 0.5, u);
		col = sc * v_tint * a;
	} else if (v_type < 4.5) {
		// ---- 碎片：硬边三角 / 菱形 ----
		float pick = fract(sd * 7.77);
		float d;
		if (pick < 0.5) {
			d = max(abs(p.x) * 1.7 + p.y * 0.9, -p.y) - 0.62;            // 三角
		} else {
			d = abs(p.x) * 1.5 + abs(p.y) * 0.85 - 0.72;                 // 菱形
		}
		float aa = 0.035;
		float body = 1.0 - smoothstep(-aa, aa, d);
		float edge = 1.0 - smoothstep(0.0, 0.2, -d);
		float cool = smoothstep(0.1, 0.75, u);
		vec3 sc = mix(nv_ramp(0.86 - cool * 0.5 + edge * 0.2), c_dark.rgb * 1.3, cool * (1.0 - edge * 0.6));
		float k = 1.0 - smoothstep(0.82, 1.0, u);
		col = sc * v_tint * body * k;
		a = body * k;
		col += c_body.rgb * v_tint * max(exp(-r * r * 3.0) - 0.05, 0.0) * 0.3 * (1.0 - cool) * (1.0 - body);
	} else if (v_type < 5.5) {
		// ---- 星闪 ----
		float tw = 0.55 + 0.45 * sin(now * (9.0 + sd * 11.0) + sd * 50.0);
		float k = sin(clamp(u, 0.0, 1.0) * 3.14159) * tw;
		float cross = exp(-abs(p.x) * 26.0) * exp(-abs(p.y) * 3.2) + exp(-abs(p.y) * 26.0) * exp(-abs(p.x) * 3.2);
		float dot_ = exp(-r * r * 30.0);
		float edge = 1.0 - smoothstep(0.7, 1.0, r);
		col = (c_core.rgb * (cross * 0.9 + dot_ * 1.2) + v_tint * exp(-r * r * 5.0) * 0.25) * k * edge * mix(vec3(1.0), v_tint, 0.5);
		a = dot_ * k * 0.4;
	} else {
		// ---- 余烬 ----
		float fl = 0.6 + 0.4 * sin(now * (13.0 + sd * 9.0) + sd * 70.0);
		float k = (1.0 - smoothstep(0.6, 1.0, u)) * smoothstep(0.0, 0.05, u) * fl;
		float core = exp(-r * r * 20.0);
		float halo = max(exp(-r * r * 3.5) - 0.03, 0.0);
		vec3 hot = mix(c_body.rgb, c_core.rgb, v_heat * (1.0 - u));
		col = (hot * core * 1.3 + c_body.rgb * halo * 0.45) * v_tint * k;
		a = core * k * 0.7;
	}
	col *= gain;
	ALBEDO = nv_tone(col) * v_near;
	ALPHA = clamp(a, 0.0, 1.0) * v_near;
}
