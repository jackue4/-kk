// 涩谷海岸（CO-01）的地表：沙滩 / 草坡 / 岩壁 / 铺装，分区图 co_land（R 沙 G 岩 B 铺装 A 大块深浅）。平涂色块 + 两档草色，不要脏噪声。
shader_type spatial;
#define CEL_CUT 0.24
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform sampler2D zone : filter_linear, repeat_disable;
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_t : filter_linear_mipmap_anisotropic, repeat_enable;      // 岩壁明暗（Poly Haven marble_cliff_03，CC0，手绘化处理过）
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform float sea = 2.0;
uniform sampler2DArray gnd : filter_linear_mipmap_anisotropic, repeat_enable;      // CL-01 地面贴图（cl_life 灌；层号见 city_ground）
uniform float gnd_on = 0.0;
uniform float pave_dim = 0.0;              // 夜里沙滩 / 铺装 / 浅色岩石压几成（草不压），和城里 city_ground 同一个意思
varying vec3 w;
varying vec3 wn;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}
void fragment() {
	vec4 z = texture(zone, (w.xz + 2048.0) / 4096.0);
	float n1 = texture(noise, w.xz * 0.011).r;
	float n2 = texture(noise, w.xz * 0.047 + 0.3).r;
	float n3 = texture(noise, w.xz * 0.21 + 0.7).r;
	vec3 n = normalize(wn);
	// 草：两档绿 + 偶尔一片嫩黄，边缘硬一点像手绘
	float g = z.a * 0.55 + n1 * 0.30 + n2 * 0.15;
	vec3 grass = mix(vec3(0.37, 0.57, 0.31), vec3(0.53, 0.68, 0.36), smoothstep(0.46, 0.50, g));
	grass = mix(grass, vec3(0.68, 0.77, 0.42), smoothstep(0.60, 0.63, g));
	float near = 1.0 - smoothstep(25.0, 110.0, distance(w, CAMERA_POSITION_WORLD));
	vec3 blade = gnd_on > 0.5 ? vec3(0.56, 0.74, 0.36) / vec3(0.56, 0.74, 0.36) : texture(surf, vec3(w.xz * 0.25, 9.0)).rgb / vec3(0.56, 0.74, 0.36);
	grass *= mix(vec3(1.0), clamp(blade, vec3(0.6), vec3(1.5)), 0.55 * near) * (0.98 + 0.05 * smoothstep(0.52, 0.58, n3));
	if (gnd_on > 0.5) {
		vec3 gt = texture(gnd, vec3(w.xz * 0.2, 3.0)).rgb;
		grass *= mix(vec3(1.0), gt / vec3(0.533, 0.675, 0.353), 1.0 - smoothstep(60.0, 190.0, distance(w, CAMERA_POSITION_WORLD)) * 0.7);
	}
	// 岩壁：横向层理，冷灰偏蓝紫
	vec2 ruv = abs(n.x) > abs(n.z) ? w.zy : w.xy;
	float st = texture(noise, vec2(ruv.x * 0.012, ruv.y * 0.085)).r;
	float st2 = texture(noise, vec2(ruv.x * 0.05, ruv.y * 0.02) + 0.4).r;
	vec3 rock = mix(vec3(0.58, 0.60, 0.70), vec3(0.76, 0.77, 0.82), smoothstep(0.44, 0.50, st));
	rock = mix(rock, vec3(0.88, 0.87, 0.87), smoothstep(0.60, 0.64, st * 0.6 + st2 * 0.4));
	rock *= 0.95 + 0.05 * smoothstep(0.42, 0.5, st2);
	float rk = texture(rock_t, vec2(ruv.x, -ruv.y) / 13.0).r;
	float rk2 = texture(rock_t, vec2(ruv.x, -ruv.y) / 41.0 + 0.3).r;
	rock *= mix(1.0, rk / 0.80, 0.85) * mix(1.0, rk2 / 0.80, 0.45);
	rock += vec3(0.02, 0.01, -0.02) * (rk - 0.7) * 4.0;
	// 沙：浅奶油，近水湿沙深一档
	vec3 sand = mix(vec3(0.95, 0.88, 0.74), vec3(0.99, 0.94, 0.82), smoothstep(0.45, 0.55, n2));
	sand *= 0.985 + 0.02 * smoothstep(0.5, 0.56, texture(noise, vec2(w.x * 0.06, w.z * 0.35)).r);
	if (gnd_on > 0.5) {
		sand *= texture(gnd, vec3(w.xz * 0.2, 4.0)).rgb / vec3(0.965, 0.905, 0.785);
	}
	sand = mix(sand * vec3(0.80, 0.78, 0.78), sand, smoothstep(sea + 0.40, sea + 0.62, w.y + (n2 - 0.5) * 0.5));
	float pw = fwidth(z.b) * 0.8 + 0.01;
	float pz = (z.b + (n3 - 0.5) * 0.06) * smoothstep(0.45, 0.75, n.y);      // 陡坡上不铺砖
	vec3 pave = texture(surf, vec3(w.xz * 0.25, 0.0)).rgb * vec3(0.97, 0.96, 0.95);
	if (gnd_on > 0.5) {
		pave = texture(gnd, vec3(w.xz / 3.2, 5.0)).rgb * (0.97 + 0.05 * n1);
	}
	float e = (n2 - 0.5) * 0.5;
	vec3 c = mix(grass, rock, smoothstep(0.42, 0.52, z.g + e * 0.6));
	c = mix(c, sand, smoothstep(0.46, 0.54, z.r + e * 0.5));
	// 铺装边上一圈浅色镶边石，草和砖分得干净
	c = mix(c, vec3(0.93, 0.92, 0.90), smoothstep(0.44 - pw, 0.44 + pw, pz));
	c = mix(c, pave, smoothstep(0.56 - pw, 0.56 + pw, pz));
	// 水下：往海水色收
	c = mix(c, vec3(0.36, 0.72, 0.74), smoothstep(sea, sea - 2.5, w.y) * 0.7);
	c *= 1.0 - pave_dim * smoothstep(0.45, 0.72, min(c.r, min(c.g, c.b)));
	ALBEDO = (srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c) * alb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
