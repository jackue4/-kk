// 三渲二测试（scripts/cel/cel_mode.gd）的描边：一张全屏面片，只在电脑 Forward+ 上用（要读法线-粗糙度缓冲）。
// 照参考图：角色和怪描线，场景（方块地形）默认不描 —— 靠粗糙度里的记号区分（cel_light.gdshaderinc 的 CEL_INK_MARK）。
// · 轮廓线：线性深度的拉普拉斯只取正值 = 这个像素比邻居更靠近镜头，线只画在前面那个物体自己的边上，一条线一个粗细
// · 内部折线：四邻法线夹角之和过阈值，只在近处画
// · 线宽随距离变细、到 line_far 淡没；天空不画
// · 墨色不是纯黑：深蓝紫掺一点底色，像画上去的
// 只输出线（ALPHA = 线的浓度），别的像素不动：画在背景虚化（back_blur.gd）之后、所有特效之前（cel_mode 排的优先级）。
// world_lines > 0 时场景也描（对照用）。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, blend_mix;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;

uniform float line_px = 1.25;          // 线的半宽（720p 下的像素）
uniform float depth_sens = 0.03;
uniform float normal_sens = 1.2;       // 皮肤模型的头发是一片片低模，阈值低了满头碎线（12-08 第一轮 0.5 太脏）
uniform vec3 ink : source_color = vec3(0.09, 0.07, 0.17);
uniform float ink_strength = 0.92;
uniform float line_far = 160.0;        // 轮廓线到这里淡没（米）
uniform float crease_far = 36.0;       // 内部折线到这里淡没（米）
uniform float world_lines = 0.0;       // 场景（没带记号的）描线的浓度：0 = 不描
uniform float world_far = 120.0;
uniform float world_sens = 1.0;        // 场景线的深度阈值倍数（12-09 全局场景描线：方块地形的小台阶别每级都描，只描明显的前后关系）

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_from_raw(float d, vec2 uv, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	return lin_from_raw(texture(depth_tex, uv).r, uv, inv_proj);
}

vec3 view_normal(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

// 法线-粗糙度缓冲的 a 通道：4.7.2 实测就是粗糙度本身（没有「× 127/255、动的物体翻成 1 - x」那层打包 ——
// 照打包解码的话，粗糙度 1 的地形会被认成 0、满地描线）。记号 0.05，其它材质都在 0.26 以上
float mark_k(vec2 uv) {
	return 1.0 - step(0.1, texture(normal_tex, uv).w);
}

void fragment() {
	float sky_depth = max(lin_from_raw(0.0, vec2(0.5), INV_PROJECTION_MATRIX), lin_from_raw(1.0, vec2(0.5), INV_PROJECTION_MATRIX)) * 0.97;
	float dc = lin_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	if (dc > sky_depth) {
		discard;
	}
	float mk = mark_k(SCREEN_UV);
	float wk = mix(world_lines * (1.0 - smoothstep(world_far * 0.5, world_far, dc)), 1.0, mk);
	if (wk < 0.004) {
		discard;
	}
	float thin = mix(1.0, 0.6, smoothstep(12.0, 90.0, dc));
	vec2 px = line_px * thin * (VIEWPORT_SIZE.y / 720.0) / VIEWPORT_SIZE;
	float d1 = min(lin_depth(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX), sky_depth);
	float d2 = min(lin_depth(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX), sky_depth);
	float d3 = min(lin_depth(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX), sky_depth);
	float d4 = min(lin_depth(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX), sky_depth);
	float lap = (max(d1 + d2 - 2.0 * dc, 0.0) + max(d3 + d4 - 2.0 * dc, 0.0)) / max(dc, 0.4);
	float sens = mix(depth_sens * world_sens, depth_sens, mk);
	float edge_d = smoothstep(sens, sens * 2.2, lap) * (1.0 - smoothstep(mix(world_far, line_far, mk) * 0.45, mix(world_far, line_far, mk), dc));

	vec3 nc = view_normal(SCREEN_UV);
	float en = 0.0;
	en += 1.0 - dot(nc, view_normal(SCREEN_UV + vec2(px.x, 0.0)));
	en += 1.0 - dot(nc, view_normal(SCREEN_UV - vec2(px.x, 0.0)));
	en += 1.0 - dot(nc, view_normal(SCREEN_UV + vec2(0.0, px.y)));
	en += 1.0 - dot(nc, view_normal(SCREEN_UV - vec2(0.0, px.y)));
	float edge_n = smoothstep(normal_sens, normal_sens * 1.6, en) * (1.0 - smoothstep(crease_far * 0.4, crease_far, dc));
	// 场景只描轮廓、不描折线（方块每条棱都是折线，描了像格子纸）
	float edge = max(edge_d, edge_n * 0.6 * mk) * wk;
	if (edge < 0.004) {
		discard;
	}
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;
	ALBEDO = mix(ink, col * 0.28, 0.3);
	ALPHA = edge * ink_strength;
}
