// 涩谷外圈分区的表面材质（CE-01 第二版）：一张贴图数组（石板 / 砖 / 瓷砖 / 瓦 / 窗 / 橱窗…，_tasks/city_ext/bake_tex.py 烘）+ 一张招牌图集，
// 共用两段式三渲二。晴湾额外读参道、竹下通和道玄坂的烘焙光照与铺装。
// 顶点：COLOR.rgb = 染色，COLOR.a < 1 = 自发光份额；UV = 贴图坐标；UV2.x = 层号（0~19 表面，100 = 招牌图集，-1 = 纯色），UV2.y = 陈列 / 灯箱 / 房间号
shader_type spatial;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define CEL_BAND
#ifdef HB_LITE
#define HB_FLOW
#endif
#include "res://shaders/city_ext/hb_wards.gdshaderinc"
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
#include "res://shaders/city/hb_fit.gdshaderinc"
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D signs : filter_linear_mipmap_anisotropic;
uniform bool srgb_in = true;
uniform float glow = 1.0;
uniform float alb = 1.0;       // 兼容渲染器没有高光余量，白天浅色石板会顶到纯白：那一档压到 0.84
varying flat float v_l;
void vertex() {
	v_l = UV2.x;
	ward_display=UV2.y;
	ward_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	ward_n=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment() {
	HbFace finish=hb_face(ward_p,NORMAL,mat3(INV_VIEW_MATRIX),length(VERTEX));
	vec3 px_fit=dFdx(VERTEX),py_fit=dFdy(VERTEX);
	vec2 ux_fit=dFdx(UV),uy_fit=dFdy(UV);
	vec3 c = COLOR.rgb;
	vec3 bounce=vec3(0.);
	float dim=alb;
	vec2 dx=dFdx(UV);
	vec2 dy=dFdy(UV);
	vec3 px=dFdx(ward_p);
	vec3 py=dFdy(ward_p);
	if (v_l > 99.0) {
		c *= texture(signs, UV).rgb;
	} else if (v_l > -0.5) {
		int slot=int(v_l+.5);
#ifdef HB_LITE
		c*=texture(surf,vec3(UV,float(slot))).rgb;
#else
		c*=textureGrad(surf,vec3(UV,float(slot)),ux_fit,uy_fit).rgb;
#endif
		// SCN-12：地面几层（石板、人字砖、沥青、砂砾、草）不要凹凸，晴天不反光，和 city_ground 一样亮
		if(slot<3 || slot==8 || slot==9) {finish.grit=.92; dim=1.;}
		else {hb_fit(finish,slot,NORMAL,px_fit,py_fit,UV,ux_fit,uy_fit);}
		if(slot==12 || slot==13 || slot==14 || slot==17){finish.grit=.21;}
	}
	float e = (1.0 - COLOR.a) * glow;
	if(v_l<-.5 && e<.02) {
		bool gate=ward_p.x<0. && ward_p.z<0.;
		bool red=c.r>c.g*1.40;
		if(gate && red) {
			int coat=c.b<c.g*.75 ? 45 : 44;
			hb_dress(finish,c,coat,1.45,.068,.78);
			finish.grit=.42;
		} else {
			hb_dress(finish,c,hb_enamel(c),1.51,.024,.61);
		}
	}
	if (hb_center_on>.5) {
		vec3 ray=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
		ward_surface(c,e,bounce,ray,ward_n,UV,v_l,dx,dy,px,py,TIME,length(CAMERA_POSITION_WORLD-ward_p));
	}
	c = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	ALBEDO = c * dim * (1.0 - min(e, 1.0) * 0.6);
	EMISSION = c * e + bounce;
	NORMAL=hb_polish(NORMAL,finish);
	ROUGHNESS = finish.grit;
	METALLIC = finish.alloy*.32;
	SPECULAR = 0.0;
	HB_CAP
}
