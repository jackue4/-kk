// 苍鸿（剑）技能重构（2026-12-14，_tasks/sword_skills/DESIGN.md）：成群的飞剑，一张 MultiMesh 画完（scripts/heroes/cg_swarm.gd）。
// 负责人给的参考视频里是通透的冰蓝晶剑：亮边、亮脊、剑身里两个明暗面，周身一层柔光，钉进地里之后脚下一团光 —— 照那个画，不是 M1 那种橙金的赛璐璐剑。
// 一柄剑 = 三片面片，都绕剑的轴线朝镜头转（从哪边看都是完整的剪影）：
//   实例变换：原点 = 剑柄末端，basis.y = 剑尖方向 × 剑长（米），basis.x 的长度 = 半宽（米）。
//   UV2.x = 0 剑身 / 1 光尾 / 2 柔光；UV.x 横向 0 ~ 1；UV.y 剑身 0 柄 → 1 尖、光尾 0 头 → 1 尾、柔光 0 ~ 1。
//   INSTANCE_CUSTOM = (白热 0 ~ 1, 光尾长度（米）, 消融 0 ~ 1, 随机种子)；COLOR = (钉在地上 0 / 1, 异色剑 0 / 1, -, 透明度)。
// 消融：从剑柄那头往下一格一格碎掉（钉着的剑露在外面的是柄那头），碎的边缘烧成白热。噪声用整数哈希（两档渲染器 / 手机上结果一致）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec4 col_core : source_color = vec4(1.0, 1.0, 1.0, 1.0);      // 亮脊 / 白热
uniform vec4 col_edge : source_color = vec4(0.8, 0.96, 1.0, 1.0);     // 亮边
uniform vec4 col_body : source_color = vec4(0.27, 0.64, 1.0, 1.0);    // 剑身
uniform vec4 col_deep : source_color = vec4(0.06, 0.15, 0.5, 1.0);    // 勾边 / 握把
uniform vec4 col_glow : source_color = vec4(0.42, 0.78, 1.0, 1.0);    // 柔光 / 光尾
uniform vec4 col_alt : source_color = vec4(0.72, 0.5, 1.0, 1.0);      // 夹在里面的异色剑
uniform float halo_k = 1.0;      // 柔光多大（0 = 不画：手机档）
uniform float tail_w = 1.25;      // 光尾头上比剑身宽几倍
uniform float detail = 0.0;      // 1 = 巨剑：剑脊上刻纹 + 沿剑身流动的光
uniform float boost = 1.0;
// 远处不缩成几个像素（2026-12-14 深夜，负责人：「当玩家飞远后，就看不到技能释放命中的表现了……增加可视距离」）：
// 离镜头超过 far_ref 米的剑按距离放大（绕着剑尖放大：钉着的剑尖不动），最多 far_max 倍。0 = 不放大（缺省）
uniform float far_ref = 0.0;
uniform float far_max = 3.5;
uniform float far_pow = 1.0;      // 1 = 超过 far_ref 之后在屏幕上一样大

varying vec4 v_cus;
varying vec4 v_col;

uint hash_u(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

float hash2(ivec2 p) {
	return float(hash_u(uint(p.x) * 1973u + uint(p.y) * 9277u + 26699u) & 0xffffu) / 65535.0;
}

void vertex() {
	vec3 axis = MODEL_MATRIX[1].xyz;
	float len = max(length(axis), 1e-5);
	axis /= len;
	float wid = length(MODEL_MATRIX[0].xyz);
	vec3 base = MODEL_MATRIX[3].xyz;
	vec4 cus = INSTANCE_CUSTOM;
	float tail_len = cus.y;
	if (far_ref > 0.0 && len > 1e-3) {
		vec3 tip = base + axis * len;
		float fk = clamp(pow(length(CAMERA_POSITION_WORLD - tip) / far_ref, far_pow), 1.0, far_max);
		len *= fk;
		wid *= fk;
		tail_len *= fk;
		base = tip - axis * len;
	}
	float part = UV2.x;
	vec3 mid = base + axis * len * 0.55;
	vec3 to_cam = CAMERA_POSITION_WORLD - mid;
	vec3 side = cross(axis, to_cam);
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
	vec3 p;
	float w;
	if (part < 0.5) {
		p = base + axis * UV.y * len;
		w = wid;
	} else if (part < 1.5) {
		p = base + axis * (len * 0.62 - UV.y * tail_len);
		w = wid * tail_w * step(0.02, cus.y);
	} else {
		float stuck = COLOR.r;
		float hot = cus.x;
		vec3 c = base + axis * len * mix(0.55, 0.93, stuck);
		float hl = len * mix(0.78, 0.4, stuck) * (1.0 + 0.45 * hot);
		p = c + axis * (UV.y * 2.0 - 1.0) * hl;
		w = wid * (2.8 + 2.4 * hot) * mix(1.0, 1.9, stuck) * halo_k;
	}
	vec3 wp = p + side * (UV.x * 2.0 - 1.0) * w;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(to_cam, 0.0)).xyz);
	v_cus = cus;
	v_col = COLOR;
}

void fragment() {
	float sx = UV.x * 2.0 - 1.0;
	float px = abs(sx);
	float v = UV.y;
	float hot = clamp(v_cus.x, 0.0, 1.0);
	float dis = clamp(v_cus.z, 0.0, 1.0);
	vec3 body = mix(col_body.rgb, col_alt.rgb, step(0.5, v_col.g));
	vec3 c;
	float a = 1.0;
	if (UV2.x > 1.5) {
		// 柔光：沿剑身的一团
		if (halo_k <= 0.01) {
			discard;
		}
		vec2 q = vec2(sx, v * 2.0 - 1.0);
		float r2 = dot(q, q);
		float g = max(exp(-r2 * 3.4) - 0.034, 0.0);
		float stuck = v_col.r;
		a = g * (0.18 + 0.4 * hot + 0.24 * stuck) * (1.0 - dis);
		c = mix(mix(col_glow.rgb, body, 0.25), col_core.rgb, clamp(hot * 0.6 + exp(-r2 * 10.0) * 0.35, 0.0, 1.0));
	} else if (UV2.x > 0.5) {
		// 光尾：头上宽、往后收成一根针，中间一根白芯
		if (v_cus.y <= 0.02) {
			discard;
		}
		float hw = pow(max(1.0 - v, 0.0), 0.7);
		float d = px / max(hw, 1e-3);
		if (d > 1.0) {
			discard;
		}
		c = mix(col_core.rgb, mix(col_glow.rgb, body, 0.3), smoothstep(0.08, 0.5, d));
		a = (1.0 - d * d) * pow(max(1.0 - v, 0.0), 1.5) * 0.85;
	} else {
		// 剑身的剪影：剑首 / 握把 / 剑格（两翼上挑）/ 剑身（两个明暗面 + 亮脊 + 亮边）/ 剑尖
		float hw;
		int zone;
		if (v < 0.03) {
			hw = 0.3 * sqrt(clamp(v / 0.03, 0.0, 1.0));
			zone = 0;
		} else if (v < 0.05) {
			hw = 0.3;
			zone = 0;
		} else if (v < 0.15) {
			hw = 0.14;
			zone = 1;
		} else if (v < 0.19) {
			hw = mix(0.62, 1.0, clamp((v - 0.15) / 0.04, 0.0, 1.0));
			zone = 2;
		} else if (v < 0.215) {
			hw = 0.5;
			zone = 2;
		} else {
			hw = 0.4 * min(1.0, pow(clamp((1.0 - v) / 0.2, 0.0, 1.0), 0.8)) * mix(1.0, 0.86, smoothstep(0.215, 0.8, v));
			zone = 3;
		}
		float d = px / max(hw, 1e-3);
		if (d > 1.0) {
			discard;
		}
		if (zone == 3) {
			vec3 face = mix(body, col_edge.rgb, sx > 0.0 ? 0.32 : 0.0);
			face = mix(face, col_edge.rgb, smoothstep(0.55, 1.0, v) * 0.45);
			c = face;
			c = mix(c, col_edge.rgb, step(0.62, d));
			c = mix(c, col_deep.rgb, step(0.9, d));
			float spine = step(d, 0.13);
			if (detail > 0.5) {
				// 巨剑：亮脊断成一格一格的刻纹，一道光沿剑身往剑尖流
				spine = step(d, 0.1) * step(0.22, fract(v * 22.0));
				float flow = smoothstep(0.75, 1.0, fract(v * 3.0 - TIME * 1.6));
				c = mix(c, col_edge.rgb, flow * 0.55 * step(d, 0.62));
				c = mix(c, col_core.rgb, step(abs(d - 0.36), 0.03) * 0.7);
			}
			c = mix(c, col_core.rgb, spine);
		} else if (zone == 2) {
			c = mix(col_edge.rgb, col_deep.rgb, step(0.82, d));
			c = mix(c, body, step(d, 0.3));
		} else if (zone == 1) {
			c = mix(col_deep.rgb, body, step(0.5, fract(v * 46.0)) * 0.55);
		} else {
			c = mix(body, col_deep.rgb, step(0.78, d));
		}
		c = mix(c, col_core.rgb, hot * 0.88);
		if (dis > 0.001) {
			// 消融：一格一格的晶屑，从柄那头往剑尖碎
			float cells = detail > 0.5 ? 60.0 : 26.0;
			ivec2 cell = ivec2(int(floor(v * cells)) + int(v_cus.w * 977.0), int(floor(UV.x * 3.0)));
			float g = hash2(cell) * 0.5 + v * 0.5;
			float th = dis * 1.18 - 0.06;
			if (g < th) {
				discard;
			}
			c = mix(c, col_core.rgb, step(g, th + 0.1));
		}
	}
	ALBEDO = c * boost;
	ALPHA = clamp(a * v_col.a, 0.0, 1.0);
}
