// 涩谷海岸（CO-01）建筑 / 小件 / 树 / 列车的表面：贴图层和 ce_surf 同一套，多了几种程序画的层（黄黑警示、盲道、道床、红白环带、电线）。
// 顶点：COLOR = 颜色 × 每份实例的染色（a < 1 = 自发光份额）、UV 贴图坐标、UV2.x 层号
shader_type spatial;
#include "res://shaders/city/hb_cap.gdshaderinc"
#ifdef HB_LITE
// 手机：浜町的巷道和它的投影只有靠着那条街的网格带（CO_HAMA）
#define HB_FLOW
#else
#define CO_HAMA
#endif
#define CEL_SOFT 0.0
#define HB_REACH
varying flat float v_l;
#define CEL_CAST (v_l > 35.5 && v_l < 36.5 ? 0.0 : 1.0)
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
#include "res://shaders/city/hb_fit.gdshaderinc"
#ifdef CO_HAMA
#include "res://shaders/city_coast/hama_lane.gdshaderinc"
#endif
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D signs : filter_linear_mipmap_anisotropic;
uniform sampler2D signs2 : filter_linear_mipmap_anisotropic;
uniform bool srgb_in = true;
uniform float glow = 1.0;
uniform float alb = 1.0;
uniform float sway = 0.0;          // 树冠随风轻轻晃（米）
varying vec4 v_c;
varying float v_y;
varying vec3 fixture;
void vertex() {
	v_l = UV2.x;
	v_c = COLOR;
	v_y = VERTEX.y;
	fixture = VERTEX;
	if (UV2.y < -0.5 && !IN_SHADOW_PASS) VERTEX += transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz) * (-0.002 * UV2.y);      // 贴在别的面上的薄面（车道线、停止线、砖带）往镜头拉 0.2% × 级别：画面位置不变，远处不闪（SCN-11）
	if (sway > 0.0) {
		vec3 w = MODEL_MATRIX[3].xyz;
		VERTEX.xz += vec2(sin(TIME * 1.3 + w.x * 0.07 + VERTEX.y), cos(TIME * 1.1 + w.z * 0.06)) * sway * clamp(VERTEX.y * 0.2, 0.0, 1.0);
	}
}
void fragment() {
	HbFace finish=hb_face(fixture,NORMAL,transpose(mat3(MODEL_MATRIX))*mat3(INV_VIEW_MATRIX),length(VERTEX));
	vec3 px_fit=dFdx(VERTEX),py_fit=dFdy(VERTEX);
	vec2 ux_fit=dFdx(UV),uy_fit=dFdy(UV);
	vec3 c = v_c.rgb;
	if (v_l > 100.5) {
		c *= texture(signs2, UV).rgb;
	} else if (v_l > 99.0) {
		c *= texture(signs, UV).rgb;
	} else if (v_l > 34.5) {
		c *= 1.0;                                                     // 电线
	} else if (v_l > 33.5) {
		c = mix(vec3(0.97), vec3(0.86, 0.22, 0.24), step(0.5, fract(UV.y * 2.0 + UV.x)));   // 红白斜环（站台立柱）
	} else if (v_l > 32.5) {
		// 道床：浅灰碎石 + 枕木（UV = 横向米, 沿线米）
		float s = fract(UV.y / 0.64);
		float aw = fwidth(UV.y / 0.64);
		float tie = smoothstep(0.30 - aw, 0.30 + aw, s) * (1.0 - smoothstep(0.70 - aw, 0.70 + aw, s)) * (1.0 - smoothstep(1.16, 1.2, abs(UV.x)));
		tie *= 1.0 - smoothstep(0.35, 0.9, aw);
		vec3 st = texture(surf, vec3(UV * 0.5, 8.0)).rgb * vec3(0.92, 0.90, 0.90);
		c = mix(st, vec3(0.60, 0.50, 0.46), tie);
	} else if (v_l > 31.5) {
		vec2 q = fract(UV / 0.3);
		float d = length(fract(UV / 0.1) - 0.5);
		float ln = step(0.96, max(q.x, q.y));
		c = vec3(1.0, 0.82, 0.22) * (1.0 - 0.10 * ln) * mix(1.0, 1.0 + 0.10 * step(d, 0.26) - 0.05, 1.0 - smoothstep(0.1, 0.4, fwidth(UV.x) * 10.0));
	} else if (v_l > 30.5) {
		float s = fract((UV.x + UV.y) * 1.4);
		float aw = fwidth(s);
		c = mix(vec3(0.98, 0.78, 0.12), vec3(0.14, 0.14, 0.17), step(0.5, s));
	} else if (v_l > -0.5) {
		int slot=int(v_l+.5);
#ifdef HB_LITE
		c*=texture(surf,vec3(UV,float(slot))).rgb;
#else
		c*=textureGrad(surf,vec3(UV,float(slot)),ux_fit,uy_fit).rgb;
#endif
		hb_fit(finish,slot,NORMAL,px_fit,py_fit,UV,ux_fit,uy_fit);
	} else if(v_c.a>.95) {
		hb_dress(finish,c,hb_enamel(c),1.6,.027,.86);
	}
	float pool=0.;
	hb_solar_cut=0.;
#ifdef CO_HAMA
	vec3 world=(MODEL_MATRIX*vec4(fixture,1.)).xyz;
	vec2 horiz=dFdx(world.xz),vert=dFdy(world.xz);
	if(local_on && world.z>956. && world.z<1198. && abs(world.x)<766. && world.y<20.
			&& v_l<1.5 && v_c.a>.95 && (mat3(INV_VIEW_MATRIX)*NORMAL).y>.81) {
		float shade;
		hama_causeway(c,finish,world.xz,horiz,vert);
		pool=hama_shade(c,finish,world,shade);
		c*=1.-(.24*smoothstep(.45,1.,local_weather.x)+.18*local_weather.y)*smoothstep(.40,.47,min(c.r,min(c.g,c.b)));
		hb_solar_cut=shade;
	}
#endif
	c = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	float e = v_c.a < 0.08 ? 1.15 : (1.0 - v_c.a) * glow;                 // 灯管、灯泡：全亮
	ALBEDO = c * alb * (1.0 - min(e, 1.0) * 0.6);
	EMISSION = c * (vec3(e)+pool*vec3(.69,.394,.157));
	NORMAL=hb_polish(NORMAL,finish);
	ROUGHNESS = finish.grit;
	METALLIC = finish.alloy*.32;
	SPECULAR = 0.0;
	HB_CAP
}
