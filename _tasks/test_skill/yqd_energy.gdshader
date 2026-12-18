shader_type spatial;
// 球、外壳、光柱、星芒与贴地光斑共用着色器，闪电的折线和蓝边由独立网格表现，避免被叠加发光冲淡。
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 core_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 edge_color : source_color = vec4(0.25, 0.62, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 6.0) = 1.0;
// 1 = 整球实心发光；0 = 只有边缘亮（泡泡 / 冲击波壳）
uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform float rim_power : hint_range(0.5, 8.0) = 2.5;
// 表面流动能量纹的强度和速度
uniform float swirl : hint_range(0.0, 4.0) = 1.0;
// 1 = 光柱：沿 UV.y 从亮渐隐到暗
uniform float streak : hint_range(0.0, 1.0) = 0.0;
// 0 = 3D 能量球/光柱，1 = 面向镜头的爆炸星芒，2 = 贴地爆炸光斑
uniform float fx_mode : hint_range(0.0, 2.0) = 0.0;

varying vec3 v_pos;

void vertex() {
	v_pos = VERTEX;
	if (fx_mode > 0.5 && fx_mode < 1.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	if (fx_mode > 0.5 && fx_mode < 1.5) {
		// 爆心星芒光效：锐利光核 + 多层不等长尖锐放射光芒 + 十字/斜向耀斑（强烈外溢四射感，不糊白）
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float edge_fade = smoothstep(1.0, 0.72, r);
		float glow = exp(-r * r * 16.0);
		float halo = exp(-r * 5.8) * 0.26;
		float h_flare = exp(-abs(p.y) * 34.0) * exp(-abs(p.x) * 1.9) * 1.05;
		float v_flare = exp(-abs(p.x) * 38.0) * exp(-abs(p.y) * 2.8) * 0.62;
		// 两条 45° 斜向耀斑，强化光芒四射张力
		vec2 d45 = vec2(p.x + p.y, p.x - p.y) * 0.7071;
		float diag = (exp(-abs(d45.x) * 36.0) * exp(-abs(d45.y) * 2.8)
				+ exp(-abs(d45.y) * 36.0) * exp(-abs(d45.x) * 2.8)) * 0.42;
		float ang = atan(p.y, p.x);
		float s1 = pow(max(cos(ang * 5.0 + 0.4 + TIME * 1.1 * swirl), 0.0), 12.0);
		float s2 = pow(max(cos(ang * 9.0 - 0.7 - TIME * 0.85 * swirl), 0.0), 14.0);
		float s3 = pow(max(cos(ang * 15.0 + 1.3 + TIME * 0.6 * swirl), 0.0), 16.0);
		float ray_reach = smoothstep(1.0, 0.08, r) * smoothstep(0.02, 0.14, r);
		float rays = (s1 * 0.95 + s2 * 0.72 + s3 * 0.55) * ray_reach;
		float light = (glow + halo + h_flare + v_flare + diag + rays) * edge_fade;
		float hot = clamp(glow * 1.2 + h_flare * 0.65 + v_flare * 0.45 + rays * 0.42, 0.0, 1.0);
		vec3 col = mix(edge_color.rgb, core_color.rgb, hot);
		ALBEDO = col * intensity;
		ALPHA = clamp(light, 0.0, 1.0);
	} else if (fx_mode >= 1.5) {
		// 贴地爆炸光斑：中心强照亮 + 外缘光环 + 沿地表四射外溢的放射光纹
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float mask = smoothstep(1.0, 0.84, r);
		float pool = exp(-r * r * 4.5) * 0.78;
		float ring = exp(-pow((r - 0.76) / 0.068, 2.0)) * 0.95;
		float ang = atan(p.y, p.x);
		float spill = (pow(max(cos(ang * 10.0 + 0.3), 0.0), 6.0) * 0.55
				+ pow(max(cos(ang * 16.0 - 0.9), 0.0), 8.0) * 0.40)
				* smoothstep(1.0, 0.22, r) * smoothstep(0.15, 0.45, r);
		float light = (pool + ring + spill) * mask;
		float hot = clamp(pool * 0.7 + ring * 0.6 + spill * 0.45, 0.0, 1.0);
		vec3 col = mix(edge_color.rgb, core_color.rgb, hot);
		ALBEDO = col * intensity;
		ALPHA = clamp(light, 0.0, 1.0);
	} else {
		vec3 n = normalize(NORMAL);
		if (!FRONT_FACING) {
			n = -n;
		}
		float ndv = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
		float rim = pow(1.0 - ndv, rim_power);
		vec3 p = normalize(v_pos + vec3(0.0001));
		float flow = sin(p.y * 7.0 + TIME * 3.0 * swirl + sin(p.x * 6.0 - TIME * 2.0 * swirl) * 1.6)
				* sin(p.z * 5.0 + p.x * 4.0 + TIME * 1.7 * swirl);
		float band = clamp(flow * 0.5 + 0.5, 0.0, 1.0);
		vec3 col = mix(core_color.rgb, edge_color.rgb, clamp(rim * 1.3, 0.0, 1.0));
		col += edge_color.rgb * band * swirl * 0.22 * (0.35 + rim);
		float a = mix(rim, 1.0, fill);
		if (streak > 0.5) {
			float fade = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.5);
			a = fade * mix(0.25, 1.0, ndv);
			col = mix(edge_color.rgb, core_color.rgb, fade * fade);
		}
		if (!FRONT_FACING) {
			a *= 0.55;
		}
		ALBEDO = col * intensity;
		ALPHA = clamp(a, 0.0, 1.0);
	}
}
