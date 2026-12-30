// 场景轮廓线的省显卡版（PF-185，画质「流畅（PC）」用），接在 cel_ink_fast.gdshader 后面画，角色的像素不重复画。
// 只看深度，算法和 cel_ink.gdshader 的场景那一份一样：只描前后关系、不描折线，到 world_far 淡没。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, blend_mix;
stencil_mode read, compare_not_equal, 37;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform float line_px = 1.25;
uniform float depth_sens = 0.03;
uniform vec3 ink : source_color = vec3(0.09, 0.07, 0.17);
uniform float ink_strength = 0.92;
uniform float world_lines = 0.0;
uniform float world_far = 120.0;
uniform float world_sens = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return min(-v.z / v.w, 1e5);
}

void fragment() {
	float dc = lin_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	if (dc >= world_far) {
		discard;
	}
	float thin = mix(1.0, 0.6, smoothstep(12.0, 90.0, dc));
	vec2 px = line_px * thin * (VIEWPORT_SIZE.y / 720.0) / VIEWPORT_SIZE;
	float d1 = lin_depth(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float d2 = lin_depth(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float d3 = lin_depth(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d4 = lin_depth(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float lap = (max(d1 + d2 - 2.0 * dc, 0.0) + max(d3 + d4 - 2.0 * dc, 0.0)) / max(dc, 0.4);
	float sens = depth_sens * world_sens;
	float edge = smoothstep(sens, sens * 2.2, lap) * (1.0 - smoothstep(world_far * 0.45, world_far, dc))
			* world_lines * (1.0 - smoothstep(world_far * 0.5, world_far, dc));
	if (edge < 0.004) {
		discard;
	}
	ALBEDO = ink * (0.7 / 0.916);
	ALPHA = edge * ink_strength * 0.916;
}
