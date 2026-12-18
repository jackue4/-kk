// VS-01 载具：氮气点火的音爆云（2026-12-17 负责人「车后面加音爆 + 空气波动，按氮气档分层」）。
// 一截往后张开的锥壳罩在车尾（vh_fx.gd 的 _cone 网格：UV.x 绕一圈、UV.y 0 = 车身中段 → 1 = 车后），
// 像超音速时那圈白色的激波云：壳的边上亮、中间透；一缕缕顺着往后撕开的雾丝，随寿命从边上被噪声蚀掉，不是一个实心罩子。
// u 0 → 1 = 一生；k = 浓度（档越高越浓）；col = 雾的颜色（蓝氮偏冷白、黄氮偏暖白）；prism = 至臻车的边上一层虹彩
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D nz : filter_linear_mipmap, repeat_enable;
uniform float u = 1.0;
uniform float k = 1.0;
uniform vec3 col = vec3(0.78, 0.90, 1.0);
uniform float prism = 0.0;
varying float v_z;
varying float v_a;

void vertex() {
	v_z = UV.y;
	v_a = UV.x;
	float grow = 1.0 - pow(1.0 - u, 3.0);
	VERTEX.xy *= mix(0.32, 1.0, sqrt(v_z)) * mix(0.72, 1.18, grow);
	VERTEX.z *= mix(0.75, 1.12, grow);
}

void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - f, 1.5);
	float s1 = texture(nz, vec2(v_a * 5.0, v_z * 0.5 - u * 1.4)).b;
	float s2 = texture(nz, vec2(v_a * 13.0 + 0.3, v_z * 0.9 - u * 2.3)).g;
	float streak = smoothstep(0.36, 0.92, s1 * 0.6 + s2 * 0.6);
	float along = smoothstep(0.0, 0.22, v_z) * (1.0 - smoothstep(0.50, 1.0, v_z + (s1 - 0.5) * 0.4));
	float life = smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.30, 1.0, u));
	float eat = smoothstep(u * 0.85, u * 0.85 + 0.22, s2);
	float a = (0.55 + 0.65 * rim) * streak * along * life * eat * k;      // 从车后正对着看时壳几乎都是正面：底子要够，不然看不见
	vec3 c = mix(col, vec3(1.0), rim * 0.25);
	if (prism > 0.0) {
		vec3 h = 0.5 + 0.5 * cos(6.2831853 * (v_a * 2.0 + v_z * 1.3 + vec3(0.0, 0.33, 0.67)));
		c = mix(c, h, prism * rim * 0.55);
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	c = pow(max(c, vec3(0.0)), vec3(2.2));
#endif
	ALBEDO = c * a * 0.85;
}
