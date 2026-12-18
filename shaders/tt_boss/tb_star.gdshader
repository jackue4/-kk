// TB-01 一颗发光的星（日核 = 被黑洞吸着的三颗小太阳）：一张永远正对镜头的面片，预乘混合 —— 白芯 + 柔和光晕 + 一圈转着的日冕丝 + 四道细长的星芒。
// 和黑洞（tb_hole.gdshader）一个路数：不描边、不硬切，光晕是这里画出来的（兼容渲染器没有泛光也一样）。hurt = 挨打时闪一下。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 c_core : source_color = vec4(1.0, 0.98, 0.9, 1.0);
uniform vec4 c_mid : source_color = vec4(1.0, 0.74, 0.3, 1.0);
uniform vec4 c_far : source_color = vec4(1.0, 0.36, 0.12, 1.0);
uniform float t = 0.0;
uniform float seed = 0.0;
uniform float power = 1.0;
uniform float hurt = 0.0;

void vertex() {
	mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mv = mv * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = mv;
	MODELVIEW_NORMAL_MATRIX = mat3(mv);
}

float sq(float v) {
	return v * v;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float edge = smoothstep(1.0, 0.6, r);
	float a = atan(p.y, p.x) / TAU;
	float n = textureLod(noise_tex, vec2(a * 3.0 + seed + t * 0.03, r * 1.1 - t * 0.10), 1.0).r;
	float core = exp(-sq(r / 0.16));
	float body = exp(-sq(r / 0.30));
	float corona = exp(-sq((r - 0.30) / 0.16)) * (0.2 + 2.2 * n * n);
	float halo = pow(clamp(0.22 / max(r, 0.22), 0.0, 1.0), 1.8) * 0.55;
	// 四道星芒（慢慢转）
	float ca = cos(t * 0.15 + seed);
	float sa = sin(t * 0.15 + seed);
	vec2 s = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca);
	float flare = exp(-abs(s.y) * 46.0) * exp(-abs(s.x) * 2.6) + exp(-abs(s.x) * 46.0) * exp(-abs(s.y) * 2.6);
	vec3 col = c_core.rgb * (core * 1.5 + flare * 0.6) + c_mid.rgb * (body * 0.8 + corona * 0.8) + c_far.rgb * (halo * 0.7 + corona * 0.4);
	col = mix(col, c_core.rgb * (core + body + corona) * 1.8, clamp(hurt, 0.0, 1.0));
	// 软压到 1 以内：关卡开着泛光，过 1 的会糊成一大团白
	vec3 o = vec3(1.0) - exp(-col * edge * power * 1.2);
	ALBEDO = o;
	// 同 tb_hole：亮处压背景（留两成给关卡的泛光，星星本来就该晕一点）
	ALPHA = max(clamp(core * 1.2, 0.0, 0.9) * edge, max(o.r, max(o.g, o.b)) * 0.8);
}
