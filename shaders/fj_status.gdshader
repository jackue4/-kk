// 法诀 · 身上的元素状态（scripts/fajue/fj_elem.gd 摆的小面片，永远朝镜头）：
//   mode 0 毒泡：一圈亮边的泡、左上一点高光、外面一圈深绿的边（亮地面上读得出）；
//   mode 1 火舌：下圆上尖的一簇火，芯子黄白、身子橙、边上暗红，自己扭、自己抖。
// 每个面片按自己在世界里的位置取一个随机数（不用每个面片一份材质）。blend_mix，不做加色。
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform vec4 col_hi : source_color = vec4(0.85, 1.0, 0.6, 1.0);
uniform vec4 col_body : source_color = vec4(0.45, 0.9, 0.25, 1.0);
uniform vec4 col_dark : source_color = vec4(0.05, 0.2, 0.04, 1.0);
uniform float alpha = 1.0;

varying float seed;

float hash1(vec3 p) {
	uvec3 q = uvec3(ivec3(floor(p * 7.0)));
	uint h = q.x * 374761393u + q.y * 668265263u + q.z * 2246822519u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float(h & 0xFFFFu) / 65535.0;
}

void vertex() {
	seed = hash1(MODEL_MATRIX[3].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 c = col_body.rgb;
	float a = 0.0;
	if (mode == 0) {
		float r = length(p);
		float aa = max(fwidth(r) * 1.5, 0.03);
		float body = 1.0 - smoothstep(0.82 - aa, 0.82, r);
		float rim = smoothstep(0.62, 0.8, r) * body;
		float edge = (1.0 - smoothstep(0.9, 0.9 + aa, r)) * smoothstep(0.78, 0.84, r);
		float hl = exp(-dot(p - vec2(-0.3, -0.34), p - vec2(-0.3, -0.34)) * 22.0);
		c = mix(col_body.rgb * 0.55, col_body.rgb, rim);
		c = mix(c, col_hi.rgb, clamp(hl * 1.4, 0.0, 1.0));
		c = mix(c, col_dark.rgb, edge);
		a = max(max(body * (0.3 + 0.65 * rim), hl), edge * 0.9);
	} else {
		// 火舌：t 0 底 … 1 尖
		float t = 1.0 - UV.y;
		float sway = sin(t * 5.0 + TIME * 9.0 + seed * 40.0) * 0.16 * t + sin(TIME * 13.0 + seed * 17.0) * 0.04 * t;
		float x = p.x - sway;
		float flick = 0.88 + 0.12 * sin(TIME * 17.0 + seed * 23.0);
		float halfw = 0.72 * pow(max(1.0 - t / flick, 0.0), 0.65) * smoothstep(-0.05, 0.22, t);
		float aa = max(fwidth(x) * 1.5, 0.03);
		float body = 1.0 - smoothstep(halfw - aa, halfw, abs(x));
		float edge = body * smoothstep(halfw * 0.7, halfw, abs(x));
		float core = (1.0 - smoothstep(halfw * 0.25, halfw * 0.55, abs(x))) * (1.0 - smoothstep(0.25, 0.7, t));
		c = mix(col_body.rgb, col_hi.rgb, core);
		c = mix(c, col_dark.rgb, edge * 0.85);
		a = body * (1.0 - smoothstep(0.75, 1.0, t / flick) * 0.5);
	}
	ALBEDO = c;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
