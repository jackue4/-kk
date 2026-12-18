shader_type spatial;
// TT-01 铁塔周围漂着的碎片（参考图：空中散着的红色碎晶 / 碎块）。MultiMesh，INSTANCE_CUSTOM = (相位, 浮动幅度米, 自转速度, 类型)
// 类型 0 = 红色碎晶：深红本体 + 硬边的亮红轮廓光（朝镜头的边）；类型 1 = 碎地块：暗紫灰的石块，裂缝里透红光
// 动：绕自己的竖轴慢慢转、上下慢慢浮（不闪、不抖）
render_mode cull_back;
#define CEL_RIM 0.5
#include "res://shaders/cel/cel_light.gdshaderinc"

uniform bool srgb_in = true;
uniform vec3 shard_c = vec3(0.70, 0.07, 0.16);
uniform vec3 shard_edge = vec3(1.0, 0.32, 0.42);
uniform vec3 rock_c = vec3(0.30, 0.22, 0.38);
uniform vec3 crack_c = vec3(1.0, 0.22, 0.20);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying float v_type;
varying vec3 v_lp;
varying vec3 v_ln;

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	float a = TIME * cu.z + cu.x * 6.2831;
	float ca = cos(a);
	float sa = sin(a);
	// 先绕本地竖轴转，再加一点前后摆
	vec3 p = VERTEX;
	p = vec3(p.x * ca - p.z * sa, p.y, p.x * sa + p.z * ca);
	vec3 n = NORMAL;
	n = vec3(n.x * ca - n.z * sa, n.y, n.x * sa + n.z * ca);
	float tl = sin(TIME * 0.23 + cu.x * 9.0) * 0.18;
	float ct = cos(tl);
	float st = sin(tl);
	p = vec3(p.x, p.y * ct - p.z * st, p.y * st + p.z * ct);
	n = vec3(n.x, n.y * ct - n.z * st, n.y * st + n.z * ct);
	// 浮：幅度是世界米，除掉实例的缩放
	float sc = length(MODEL_MATRIX[0].xyz);
	p.y += sin(TIME * 0.31 + cu.x * 6.2831) * cu.y / max(sc, 0.01);
	VERTEX = p;
	NORMAL = n;
	v_type = cu.w;
	v_lp = VERTEX;
	v_ln = n;
}

void fragment() {
	vec3 col;
	vec3 emit = vec3(0.0);
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	if (v_type < 0.5) {
		// 碎晶：面朝上的亮一档、轮廓一圈硬边亮红
		col = shard_c * (0.85 + 0.3 * step(0.55, v_ln.y));
		float rim_e = smoothstep(0.62, 0.66, fres);
		emit = shard_edge * rim_e * 1.12 + shard_c * 0.45;
	} else {
		// 碎地块：顶面一层深色「路面」、侧面石头，裂缝透红光（三向投影的噪声取等值线）
		vec3 an = abs(normalize(v_ln));
		vec2 uv = an.y > 0.6 ? v_lp.xz : (an.x > an.z ? v_lp.zy : v_lp.xy);
		float n = texture(noise_tex, uv * 0.08).r;
		float crack = 1.0 - smoothstep(0.012, 0.03, abs(n - 0.5));
		col = mix(rock_c, vec3(0.20, 0.17, 0.30), step(0.6, v_ln.y));
		emit = crack_c * crack * 1.25;
		col = mix(col, crack_c, crack * 0.6);
		emit += vec3(0.9, 0.3, 0.5) * smoothstep(0.66, 0.7, fres) * 0.5;
	}
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	EMISSION = srgb_in ? pow(max(emit, vec3(0.0)), vec3(2.2)) : emit;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
