// 空间跳跃（2026-11-26，scripts/space_jump.gd）：空间隧道。
// 一根两头封口的长圆筒（CylinderMesh，本地 Y 轴 = 前进方向），镜头和主角都在里面：只画内壁（cull_front），不透明、写深度，
// 外面的场景（关卡在后面载入）全被挡住。内壁是沿长度拉长的蓝青色气流 + 白色流光，flow 由脚本推（越快流得越快）；
// 前方封口是一团亮光（隧道尽头），后方封口暗一些。不吃雾、不受光。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float flow = 0.0;
uniform float half_len = 400.0;
uniform float radius = 16.0;
uniform vec4 col_a : source_color = vec4(0.08, 0.36, 0.9, 1.0);
uniform vec4 col_b : source_color = vec4(0.5, 0.95, 1.0, 1.0);

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 col;
	if (abs(lp.y) > half_len - 0.5) {
		float r = length(lp.xz) / radius;
		col = mix(vec3(0.95, 0.99, 1.0) * 1.3, col_b.rgb * 0.7, smoothstep(0.0, 1.0, r));
		if (lp.y < 0.0) {
			col *= 0.35;
		}
	} else {
		float ang = atan(lp.z, lp.x) / 6.2831853;
		float v = lp.y / 60.0;
		float n1 = texture(noise_tex, vec2(ang * 8.0, v * 0.08 + flow * 0.5)).r;
		float n2 = texture(noise_tex, vec2(ang * 5.0 + 0.37, v * 0.05 + flow * 0.3)).r;
		float streak = smoothstep(0.64, 0.9, texture(noise_tex, vec2(ang * 24.0, v * 0.03 + flow)).r);
		col = mix(col_a.rgb * 0.22, col_a.rgb, n1);
		col = mix(col, col_b.rgb, smoothstep(0.45, 0.85, n2) * 0.75);
		// 一束束青白的气流带（宽）+ 细白流光 + 偶尔一缕暖色
		float band = smoothstep(0.55, 0.8, texture(noise_tex, vec2(ang * 3.0 + 0.11, v * 0.02 + flow * 0.7)).r);
		col = mix(col, vec3(0.75, 0.97, 1.0), band * 0.55);
		col += vec3(0.9, 0.97, 1.0) * streak * 1.4;
		float warm = smoothstep(0.78, 0.92, texture(noise_tex, vec2(ang * 13.0 + 0.5, v * 0.025 + flow * 1.2)).r);
		col += vec3(1.0, 0.55, 0.65) * warm * 0.8;
		// 越往前越亮（隧道尽头有光）
		col *= 0.55 + 0.7 * smoothstep(-half_len, half_len, lp.y);
	}
	ALBEDO = col;
}
