// 苍鸿 M1 重做（2026-12-14，_tasks/sword_m1/DESIGN.md）：飞剑的剑影 + 射出去时身后的光尾。
// 一柄剑 = 两片面片（光尾 / 剑身），都绕着剑的轴线朝镜头转（从哪边看都是完整的剪影，不会只剩一条线）：
//   节点的 +Y = 剑尖方向，basis.y 的长度 = 剑长（米），basis.x 的长度 = 剑身半宽（米），原点 = 剑柄末端。
//   UV.x 横向 0 ~ 1；UV.y 剑身 0 柄 → 1 尖、光尾 0 头 → 1 尾；UV2.x 0 = 剑身 / 1 = 光尾；UV2.y = 沿轴线的位置（剑身 0 ~ 1，光尾 0 ~ -1）。
// 赛璐璐：白热的芯 → 剑色 → 深色勾边，三段硬色阶；blend_mix 不叠白（是「剑」不是光团）。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, world_vertex_coords;

uniform vec4 col_core : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform vec4 col_body : source_color = vec4(1.0, 0.6, 0.16, 1.0);
uniform vec4 col_rim : source_color = vec4(0.55, 0.1, 0.02, 1.0);
uniform float alpha = 1.0;
uniform float hot = 0.0;        // 0 ~ 1：整柄烧成白热（刚凝出来 / 射出去的那一下）
uniform float tail = 0.0;       // 光尾多长（米），0 = 没有
uniform float tail_w = 1.7;     // 光尾头上比剑身宽几倍
uniform float boost = 1.15;

void vertex() {
	vec3 axis = MODEL_MATRIX[1].xyz;
	float len = max(length(axis), 1e-4);
	axis /= len;
	float wid = length(MODEL_MATRIX[0].xyz);
	vec3 base = MODEL_MATRIX[3].xyz;
	bool is_tail = UV2.x > 0.5;
	vec3 p = base + axis * (is_tail ? (len * 0.55 + UV2.y * tail) : UV2.y * len);
	vec3 to_cam = CAMERA_POSITION_WORLD - p;
	vec3 side = cross(axis, to_cam);
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
	VERTEX = p + side * (UV.x * 2.0 - 1.0) * wid * (is_tail ? tail_w : 1.0);
	NORMAL = normalize(to_cam);
}

void fragment() {
	float px = abs(UV.x * 2.0 - 1.0);
	float v = UV.y;
	vec3 c;
	float d;
	if (UV2.x > 0.5) {
		if (tail <= 0.02) {
			discard;
		}
		// 光尾：头上宽、往后收成一根针；最后一截撕成两三缕（手绘的速度线，不是一根光柱）
		float hw = pow(max(1.0 - v, 0.0), 0.6);
		d = px / max(hw, 1e-3);
		float torn = step(0.45, v) * step(0.62, fract(px * 2.4 / max(hw, 0.05) + 0.31));
		if (d > 1.0 || torn > 0.5) {
			discard;
		}
		c = mix(col_core.rgb, col_body.rgb, step(0.3, d));
		c = mix(c, col_rim.rgb, step(0.72, d));
	} else {
		float hw;
		if (v < 0.12) {
			hw = 0.2;                                                         // 剑柄
		} else if (v < 0.19) {
			hw = 0.9;                                                         // 剑格
		} else {
			hw = 0.46 * pow(clamp((1.0 - v) / 0.26, 0.0, 1.0), 0.7);           // 剑身，最后四分之一收成尖
		}
		d = px / max(hw, 1e-3);
		if (d > 1.0) {
			discard;
		}
		c = mix(col_core.rgb, col_body.rgb, step(mix(0.34, 0.8, hot), d));
		c = mix(c, col_rim.rgb, step(mix(0.76, 0.93, hot), d));
		if (v < 0.19) {
			c = mix(col_rim.rgb, mix(col_body.rgb, col_core.rgb, hot), step(d, 0.6));      // 柄和格压暗一档
		}
	}
	ALBEDO = c * boost;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
