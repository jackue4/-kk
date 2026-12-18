// VH-01 载具：胎痕。一节一节贴地的长方片（MultiMesh 环形池）；CUSTOM = (出生时刻 % 128, 浓度, 随机, 留多久)。顺着视线往镜头挪一点点压在路面上，不跟路面闪
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D nz : filter_linear_mipmap, repeat_enable;
uniform float now = 0.0;
varying float v_a;
varying float v_r;
void vertex() {
	float age = mod(now - INSTANCE_CUSTOM.x + 128.0, 128.0);
	float life = max(INSTANCE_CUSTOM.w, 0.01);
	v_a = INSTANCE_CUSTOM.y * (1.0 - smoothstep(0.55, 1.0, age / life));
	v_r = INSTANCE_CUSTOM.z;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - min(0.05 / max(length(v.xyz), 0.1), 0.02) - 0.0012;
	if (v_a < 0.004) {
		v.xyz = vec3(0.0, 0.0, 1.0e6);
	}
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float n = texture(nz, vec2(UV.x * 0.35 + v_r, UV.y * 0.22 + v_r * 3.0)).b;
	float g = texture(nz, vec2(UV.x * 1.1, UV.y * 0.6 + v_r)).a;
	float groove = smoothstep(0.03, 0.10, abs(x - 0.42));      // 胎面中间两道沟
	float e = smoothstep(1.0, 0.80, x) * groove * mix(0.55, 1.0, n) * mix(0.7, 1.0, g);
	ALBEDO = vec3(0.012, 0.012, 0.018);
	ALPHA = clamp(e * v_a, 0.0, 1.0);
}
