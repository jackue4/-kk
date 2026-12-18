// SF-BOSS 登场：天空翻面的同时，一圈网格波从裂口底下扫过整个场景（海、桥、楼）。贴主镜头的全屏面片，只读深度（网页档也能用，同 sf_dim）。
shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D dep : hint_depth_texture, filter_nearest;
uniform vec3 hub = vec3(0.0);
uniform vec2 dir = vec2(1.0, 0.0);           // 网格朝向（桥的方向）
uniform float front = 0.0;                   // 波前走到多远（米）
uniform float k = 0.0;
uniform vec3 c_line : source_color = vec3(0.30, 0.80, 1.0);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 4375.5453); }

void fragment() {
	if (abs(distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD) - 1.0) > 0.02) {
		discard;
	}
	float d = texture(dep, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
	bool sky = d >= 0.999999;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
	bool sky = d <= 0.0000001;
#endif
	if (sky) {
		discard;
	}
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	v.xyz /= v.w;
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	vec2 r = w.xz - hub.xz;
	float rr = length(r);
	float back = front - rr;                      // > 0 = 波前已经过去多远
	float wv = exp(-abs(back) * 0.06) * 0.9 + smoothstep(0.0, 8.0, back) * exp(-max(back, 0.0) * 0.011);
	if (wv < 0.01) {
		discard;
	}
	vec2 g = vec2(dot(r, dir), dot(r, vec2(-dir.y, dir.x)));
	float cell = rr < 260.0 ? 16.0 : (rr < 900.0 ? 64.0 : 192.0);
	float px = length(v.xyz) * 0.0016;
	float gy = abs(fract(w.y / 16.0 + 0.5) - 0.5) * 16.0;
	vec2 q = abs(fract(g / cell + 0.5) - 0.5) * cell;
	float lw = 0.10 + px;
	float ln = smoothstep(lw, lw * 0.3, min(q.x, q.y)) + smoothstep(lw, lw * 0.3, gy) * 0.6 * step(6.0, w.y);
	float tile = h2(floor(g / cell + 0.5));
	float fill = step(0.80, tile) * 0.16;
	ALBEDO = c_line;
	ALPHA = clamp((ln * 0.85 + fill + exp(-abs(back) * 0.35) * 0.7) * wv * k * smoothstep(3.0, 9.0, length(v.xyz)), 0.0, 0.85);
}
