// 涩谷海岸（CO-01）的路面：干净的浅沥青 + 车道线（UV = 横向米, 沿路米；顶点色 = 左边线有没有, 右边线有没有, 中线样式, 半宽 / 20）
shader_type spatial;
#include "res://shaders/city/hb_cap.gdshaderinc"
#ifdef HB_LITE
#define HB_FLOW
#endif
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform bool srgb_in = true;
uniform float pave_dim = 0.0;      // 夜里压几成，和 city_ground 的沥青同一口径
varying vec4 f;
varying vec3 w;
void vertex() {
	f = COLOR;
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
// 线占这个像素的几成：近处边只虚一个像素，远了按宽度淡掉
float strip(float x, float h, float aw) { return clamp(min((h - abs(x)) / max(aw, 1e-4) + 0.5, 2.0 * h / max(aw, 1e-4)), 0.0, 1.0); }
void fragment() {
	HbFace finish=hb_face(w,NORMAL,mat3(INV_VIEW_MATRIX),length(VERTEX));
	float ax = fwidth(UV.x);
	float ay = fwidth(UV.y);
	float hw = f.a * 20.0;
	float n = texture(noise, w.xz * 0.02).r;
	// SCN-12：沥青直接用材质书的颜色，只留百分之几的大块深浅。补丁、车轮印、颗粒都不要
	vec3 c = hb_stock ? hb_swatch(finish, 0, 3.34).rgb : vec3(0.459, 0.467, 0.49);
	c *= 0.97 + 0.06 * n;
	vec3 wh = vec3(0.885, 0.89, 0.885);
	vec3 ye = vec3(0.93, 0.745, 0.27);
	float edge = max(strip(UV.x + hw - 0.38, 0.085, ax) * smoothstep(0.4, 0.6, f.r), strip(UV.x - hw + 0.38, 0.085, ax) * smoothstep(0.4, 0.6, f.g));
	c = mix(c, wh, edge);
	if (f.b > 0.5) {
		float d = max(strip(UV.x - 0.16, 0.065, ax), strip(UV.x + 0.16, 0.065, ax));
		c = mix(c, ye, d);
	} else if (f.b > 0.15) {
		float q = abs(fract(UV.y / 10.0) - 0.5) * 10.0;
		c = mix(c, wh, strip(UV.x, 0.08, ax) * clamp((2.5 - q) / max(ay, 1e-3) + 0.5, 0.0, 1.0));
	}
	c *= 1.0 - pave_dim * 1.7;
	ALBEDO = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;      // 和 city_ground 一样亮，兼容档不再另压一成
	ROUGHNESS = 0.92;
	SPECULAR = 0.0;
	HB_CAP
}
