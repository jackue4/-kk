// sf_claw.gdshader 的描边（next_pass）：沿径向撑出去一圈、只画背面。裁切和本体一致。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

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
	v.xz += normalize(v.xz + vec2(1e-5)) * 0.13;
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
	ALBEDO = mix(vec3(0.045, 0.015, 0.12), vec3(0.75, 0.20, 0.85), heat * 0.35);
}
