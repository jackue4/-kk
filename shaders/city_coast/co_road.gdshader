// 涩谷海岸（CO-01）的路面：干净的浅沥青 + 车道线（UV = 横向米, 沿路米；顶点色 = 左边线有没有, 右边线有没有, 中线样式, 半宽 / 20）
shader_type spatial;
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform sampler2DArray gnd : filter_linear_mipmap_anisotropic, repeat_enable;      // CL-01 地面贴图
uniform float gnd_on = 0.0;
varying vec4 f;
varying vec3 w;
void vertex() {
	f = COLOR;
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float strip(float x, float h, float aw) { return clamp((h - abs(x)) / max(aw, 1e-4) + 0.5, 0.0, 1.0) * min(1.0, 2.0 * h / max(aw, 1e-4)); }
void fragment() {
	float ax = fwidth(UV.x);
	float ay = fwidth(UV.y);
	float hw = f.a * 20.0;
	float n = texture(noise, w.xz * 0.02).r;
	float n2 = texture(noise, w.xz * 0.16 + 0.4).r;
	vec3 c = mix(vec3(0.47, 0.50, 0.57), vec3(0.51, 0.54, 0.61), smoothstep(0.46, 0.54, n));
	c *= 0.97 + 0.05 * texture(surf, vec3(w.xz * 0.25, 2.0)).g + 0.015 * smoothstep(0.5, 0.56, n2);
	if (gnd_on > 0.5) {
		c = texture(gnd, vec3(w.xz * 0.25, 0.0)).rgb * mix(0.96, 1.04, smoothstep(0.42, 0.58, n));
	}
	// 车轮常走的两道略浅
	float lane = abs(abs(UV.x) - hw * 0.5);
	c *= 1.0 + 0.035 * smoothstep(0.35, 0.0, abs(lane - 0.85));
	vec3 wh = vec3(0.97, 0.97, 0.96);
	vec3 ye = vec3(1.0, 0.79, 0.25);
	float edge = max(strip(UV.x + hw - 0.38, 0.085, ax) * smoothstep(0.4, 0.6, f.r), strip(UV.x - hw + 0.38, 0.085, ax) * smoothstep(0.4, 0.6, f.g));
	c = mix(c, wh, edge);
	if (f.b > 0.5) {
		float d = max(strip(UV.x - 0.16, 0.065, ax), strip(UV.x + 0.16, 0.065, ax));
		c = mix(c, ye, d);
	} else if (f.b > 0.15) {
		float q = abs(fract(UV.y / 10.0) - 0.5) * 10.0;
		c = mix(c, wh, strip(UV.x, 0.08, ax) * clamp((2.5 - q) / max(ay, 1e-3) + 0.5, 0.0, 1.0));
	}
	ALBEDO = (srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c) * alb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
