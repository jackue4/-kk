// 角色描边的省显卡版（PF-185，画质「流畅（PC）」用），只给角色和怪描，不描场景。
// 和 cel_ink.gdshader 的差别：
// · 认角色靠模板缓冲（角色着色器写 37），不读法线-粗糙度缓冲，场景就不用多画一张法线图；没有角色的像素显卡直接跳过
// · 不读整屏画面：底色那一份换算进透明度，结果和原来一样，整屏也不用再拷一份
// · 身体里面的折线原来看法线，这里看细一级的深度起伏
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, blend_mix;
stencil_mode read, compare_equal, 37;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform float line_px = 1.25;
uniform float depth_sens = 0.03;
uniform float fold_sens = 0.009;
uniform vec3 ink : source_color = vec3(0.09, 0.07, 0.17);
uniform float ink_strength = 0.92;
uniform float line_far = 160.0;
uniform float crease_far = 36.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return min(-v.z / v.w, 1e5);
}

void fragment() {
	float dc = lin_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float thin = mix(1.0, 0.6, smoothstep(12.0, 90.0, dc));
	vec2 px = line_px * thin * (VIEWPORT_SIZE.y / 720.0) / VIEWPORT_SIZE;
	float d1 = lin_depth(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float d2 = lin_depth(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float d3 = lin_depth(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d4 = lin_depth(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float lap = (max(d1 + d2 - 2.0 * dc, 0.0) + max(d3 + d4 - 2.0 * dc, 0.0)) / max(dc, 0.4);
	float edge_d = smoothstep(depth_sens, depth_sens * 2.2, lap) * (1.0 - smoothstep(line_far * 0.45, line_far, dc));
	float edge_n = smoothstep(fold_sens, fold_sens * 2.2, lap) * (1.0 - smoothstep(crease_far * 0.4, crease_far, dc));
	float edge = max(edge_d, edge_n * 0.6);
	if (edge < 0.004) {
		discard;
	}
	// 原式：颜色 = 0.7 墨 + 0.084 底，不透明度 = 浓度。把底色那份并进透明度：不透明度 × 0.916，颜色 = 0.7 墨 / 0.916
	ALBEDO = ink * (0.7 / 0.916);
	ALPHA = edge * ink_strength * 0.916;
}
