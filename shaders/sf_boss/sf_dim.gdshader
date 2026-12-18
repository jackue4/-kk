// SF-BOSS 场面压暗：贴主镜头的全屏面片，只读深度（网页档也能用）。比 near 远的东西压成灰蓝，主角跟前不压；
// 排在特效（半透明）前面画，所以激光、眼睛都还是亮的。k = 多狠；tint = 压成什么颜色；cut = 四角再暗一点。
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D dep : hint_depth_texture, filter_nearest;
uniform float k = 0.0;
uniform float near = 12.0;
uniform float far = 60.0;
uniform vec3 tint = vec3(0.10, 0.12, 0.22);
uniform float cut = 0.25;
uniform vec4 keep = vec4(0.0);          // xyz 世界坐标、w 半径：这一团里只压一点（Boss 自己还亮着）

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	if (abs(distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD) - 1.0) > 0.02) {
		discard;
	}
	float d = texture(dep, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
	bool sky = d >= 0.999999;
	vec3 c = tint;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
	bool sky = d <= 0.0000001;
	vec3 c = pow(tint, vec3(2.2));
#endif
	float dist = 1.0e5;
	float kp = 1.0;
	if (!sky) {
		vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		dist = length(v.xyz / v.w);
		if (keep.w > 0.0) {
			vec3 wp = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
			kp = mix(0.22, 1.0, smoothstep(keep.w * 0.8, keep.w, distance(wp, keep.xyz)));
		}
	}
	vec2 q = SCREEN_UV - 0.5;
	float a = smoothstep(near, far, dist) * k * kp + dot(q, q) * cut * k;
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 0.92);
}
