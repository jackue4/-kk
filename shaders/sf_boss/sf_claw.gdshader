// SF-BOSS 登场：从裂口里伸出来掰开空间的两只晶爪（se_gate.gd，一只手 = 一个 MultiMesh，一节 = 一块晶）。
// 面是硬的（法线按屏幕导数现算），三档平涂 + 硬高光 + 紫边；越往裂口深处越沉进黑里；在裂口外面又在平面后面的部分被「空间」挡着 → 丢掉。
// INSTANCE_CUSTOM：r = 收尖（1 = 爪尖）、g = 种子、b = 往里弯多少、a = 亮度
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/sf_boss/sf_gate.gdshaderinc"

uniform mat4 to_gate;                // 世界 → 裂口平面（米）
uniform bool clip_on = true;
uniform float heat = 0.0;            // 使劲的时候晶缝里亮起来
uniform float fade = 1.0;
uniform vec3 sun_d = vec3(0.35, 0.8, 0.45);
uniform vec3 c_dark : source_color = vec3(0.13, 0.07, 0.30);
uniform vec3 c_mid : source_color = vec3(0.42, 0.25, 0.76);
uniform vec3 c_lit : source_color = vec3(0.80, 0.68, 1.0);
uniform vec3 c_rim : source_color = vec3(1.0, 0.42, 0.95);

varying vec3 v_w;
varying flat vec4 v_c;
varying vec2 v_q;                    // x 绕一圈 · y 沿长度

void vertex() {
	v_c = INSTANCE_CUSTOM;
	vec3 v = VERTEX;
	float y = v.y;
	v.xz *= mix(1.0, pow(max(1.0 - y, 0.0), 0.75), v_c.r);
	v.z -= v_c.b * y * y;
	v_q = vec2(UV.x, y);
	v_w = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	VERTEX = v;
}

void fragment() {
	vec3 g = (to_gate * vec4(v_w, 1.0)).xyz;
	if (clip_on && g.z < 0.0) {
		vec3 c = (to_gate * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		vec3 r = g - c;
		vec2 at = (c + r * (-c.z / min(r.z, -1e-3))).xy;
		if (g_in(at) < 0.0) {
			discard;
		}
	}
	float dn = fract(dot(floor(FRAGCOORD.xy), vec2(0.754877, 0.569840)));
	if (fade < 0.999 && fade <= dn) {
		discard;
	}
	vec3 vw = normalize(CAMERA_POSITION_WORLD - v_w);
	vec3 n = normalize(cross(dFdx(v_w), dFdy(v_w)));
	n *= sign(dot(n, vw) + 1e-5);
	vec3 sd = normalize(sun_d);
	float nl = dot(n, sd);
	float nv = 1.0 - clamp(dot(n, vw), 0.0, 1.0);
	float h = g_h1(v_c.g * 17.0 + floor(v_q.x * 6.0 + 0.01) * 3.1);
	vec3 col = nl + (h - 0.5) * 0.35 > 0.30 ? c_lit : (nl + (h - 0.5) * 0.35 > -0.12 ? c_mid : c_dark);
	col *= 0.82 + 0.30 * h;
	col = mix(col, vec3(0.95, 0.94, 1.0), step(0.93, dot(n, normalize(sd + vw))) * 0.75);
	// 里面透出来的光：靠关节的地方亮、使劲时更亮
	float jn = exp(-v_q.y * 7.0) + exp(-(1.0 - v_q.y) * 9.0) * (1.0 - v_c.r);
	col += mix(c_rim, vec3(0.75, 0.85, 1.0), 0.3) * jn * (0.18 + 0.85 * heat) * v_c.a;
	col += c_rim * smoothstep(0.55, 0.95, nv) * (0.35 + 0.5 * heat);
	// 爪尖扎进空间的地方白热
	col += vec3(1.0, 0.86, 1.0) * v_c.r * smoothstep(0.72, 1.0, v_q.y) * (0.35 + heat);
	// 往深处沉
	float deep = smoothstep(10.0, 80.0, -g.z) * (clip_on ? 1.0 : 0.0);
	col = mix(col, vec3(0.05, 0.02, 0.15) + c_rim * 0.10 * nv, deep * 0.94);
	ALBEDO = col;
}
