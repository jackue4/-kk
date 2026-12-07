// 雷神宙斯 · 光液环里面的那块「透镜」（lz_vfx.gd 的 ring）：读屏幕，把环面盖住的画面往环心方向折一下（像隔着一团甩出来的液态光看过去），
// 环沿上红 / 绿 / 蓝分开采样（色散错位），外面再带两圈越来越弱的涟漪。只开零点几秒；render_priority 调到最低，在别的半透明特效之前画。
// 面片摆在环面上（不朝镜头）；UV 中心 = 环心，rim = 环在面片里的半径。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float power = 1.0;        // 0..1 淡入淡出
uniform float strength = 0.09;    // 折射幅度（占环在屏幕上半径的比例）
uniform float rim = 0.72;
uniform float disp = 0.6;         // 色散：红 / 蓝比绿多折 / 少折多少
uniform float t = 0.0;
uniform vec4 tint : source_color = vec4(0.78, 0.88, 1.0, 1.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

varying vec2 v_c;      // 环心在屏幕上的位置（SCREEN_UV）
varying vec2 v_scr;    // 环的半径在屏幕上占多少（SCREEN_UV 的横、竖单位）

void vertex() {
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vec4 cc = PROJECTION_MATRIX * c;
	v_c = cc.xy / max(cc.w, 1e-4) * 0.5 + 0.5;
	float half_size = length(MODEL_MATRIX[0].xyz) * 0.5 * rim;
	v_scr = vec2(abs(PROJECTION_MATRIX[0][0]), abs(PROJECTION_MATRIX[1][1])) * half_size / max(-c.z, 0.1) * 0.5;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) / rim;
	float mask = (1.0 - smoothstep(1.25, 1.38, r)) * power;
	vec2 sd = (SCREEN_UV - v_c) / max(v_scr, vec2(1e-5));
	float sl = length(sd);
	vec2 dir = sl > 1e-5 ? sd / sl : vec2(0.0, 1.0);
	// 环里：越靠环沿折得越狠（透镜）；环外：两圈衰减的涟漪
	float inside = 1.0 - smoothstep(0.92, 1.04, r);
	float lens = inside * r * r * (0.35 + 0.65 * r);
	float rip = (1.0 - inside) * sin((r - 1.0) * 22.0 - t * 30.0) * exp(-(r - 1.0) * 7.0) * 0.5;
	vec2 wob = (texture(noise_tex, UV * 0.9 + vec2(t * 0.6, -t * 0.4)).rg - 0.5) * inside * 0.5;
	vec2 off = (-dir * (lens + rip) + wob) * strength * v_scr * mask;
	float edge = smoothstep(0.45, 1.0, r) * inside + abs(rip);
	float dp = disp * (0.35 + 0.65 * edge);
	vec3 col;
	col.r = texture(screen_tex, SCREEN_UV + off * (1.0 + dp)).r;
	col.g = texture(screen_tex, SCREEN_UV + off).g;
	col.b = texture(screen_tex, SCREEN_UV + off * (1.0 - dp)).b;
	// 环里蒙一层很淡的冷光（液态光后面的雾气）
	col += tint.rgb * inside * (0.015 + 0.11 * r * r * r * r) * power;
	ALBEDO = col;
	ALPHA = clamp(mask * 6.0, 0.0, 1.0);
}
