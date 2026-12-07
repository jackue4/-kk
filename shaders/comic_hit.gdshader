shader_type spatial;
// 2026-12-07 命中漫画星芒（scripts/comic_hit.gd；参照 MIGHTREYA：白色尖刺星芒 + 热色边 + 重手的黑色墨线放射）。
// 公告板一片：每根尖刺长短随机、硬边三色（白芯 / 色边 / 墨线描边），k 0 → 1 时由内往外掏空、整体收细剥掉；
// rays = 1（重手）时星芒外面再放一圈细黑墨线，越往外越细。全程不半透明，画在最上层（贴在受击者身上不被身体挡）。
render_mode unshaded, cull_disabled, shadows_disabled, depth_test_disabled;

uniform vec4 core_col : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 rim_col : source_color = vec4(1.0, 0.78, 0.35, 1.0);
uniform vec4 ink_col : source_color = vec4(0.05, 0.04, 0.08, 1.0);
uniform float seed = 0.0;
uniform float spikes = 9.0;
uniform float rot = 0.0;
uniform float rays = 0.0;
uniform float k = 0.0;

float h1(float x) {
	return fract(sin(x * 127.1 + seed * 311.7) * 43758.5453);
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + rot;
	float u = a / 6.2831853 + 0.5;
	float sec = floor(u * spikes);
	float f = fract(u * spikes);
	float len = mix(0.34, 0.62, h1(sec));
	float tri = 1.0 - abs(f * 2.0 - 1.0);
	float edge = mix(0.12, len, pow(tri, 2.4)) * (1.0 - 0.45 * k);
	float hole = edge * smoothstep(0.25, 1.0, k) * 0.95;
	vec3 c = vec3(0.0);
	bool on = false;
	if (r < edge && r >= hole) {
		on = true;
		float q = (r - hole) / max(edge - hole, 0.001);
		c = q < 0.6 ? core_col.rgb : (q < 0.84 ? rim_col.rgb : ink_col.rgb);
	} else if (rays > 0.5 && r >= 0.5 && r < 1.0) {
		// 墨线放射：24 格里随机挑一半有线，每根细楔形，越往外越细，k 走到后面从里往外收掉
		float n2 = 24.0;
		float s2 = floor((u + seed * 0.13) * n2);
		float f2 = fract((u + seed * 0.13) * n2);
		float w = 0.11 * (1.0 - r) * (1.0 - k * 0.6);
		float r0 = 0.5 + 0.45 * k;
		if (h1(s2 + 50.0) > 0.45 && abs(f2 - 0.5) < w && r > r0 && r < mix(0.75, 1.0, h1(s2 + 90.0))) {
			on = true;
			c = ink_col.rgb;
		}
	}
	if (!on) {
		discard;
	}
	ALBEDO = c;
}
