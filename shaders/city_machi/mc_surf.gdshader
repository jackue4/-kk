// 涩谷·樱丘街区（MC-01）的表面：房子、路面、小件共用一份。贴图层见 _tasks/city_machi/kit.py 的 NAMES。
// 顶点：COLOR.rgb = 颜色（墙脚、檐下的暗已经乘进去）、COLOR.a = 1 − 自发光；地面层（路 / 步道 / 草）的 COLOR.a = 1 − 花瓣密度。UV 贴图坐标、UV2.x 层号。
// 对应 HB 材质书的表面用切线法线和粗糙度，乐园装饰在本岛的平面高度和边界内。
shader_type spatial;
#include "res://shaders/city/hb_cap.gdshaderinc"
#ifdef HB_LITE
// 手机：本岛的铺装和草坪只有乐园那份材质带（MC_ISLE），街区这份不带。带着不走也要多花四毫秒。
#define HB_FLOW
#else
#define MC_ISLE
#endif
#include "res://shaders/city/hb_page.gdshaderinc"
#include "res://shaders/city/hb_fit.gdshaderinc"
#include "res://shaders/city/hb_center.gdshaderinc"
#include "res://shaders/city/hb_tar.gdshaderinc"
uniform float hb_rain=0.;
uniform sampler2D hb_incline : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shaders/city_machi/mc_page.gdshaderinc"
uniform sampler2D petal : filter_linear_mipmap, repeat_enable;      // R 花瓣明暗、G 每片的编号、A 形状
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform float glow = 1.0;
uniform sampler2DArray hb_isle : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool hb_isle_on = false;
uniform float night = 0.0;
varying flat float v_l;
varying vec4 v_c;
varying vec3 v_w;
#ifdef MC_ISLE
const vec3 FAIR_BONE=vec3(.888,.854,.756);
const vec3 FAIR_EDGE=vec3(.984,.933,.849);
const vec3 FAIR_BLUE=vec3(.145,.298,.443);
const vec3 FAIR_MINT=vec3(.122,.486,.53);
const vec3 FAIR_RUST=vec3(.776,.329,.255);
const vec3 FAIR_TIDE=vec3(.581,.784,.738);
const vec3 FAIR_GILT=vec3(.926,.651,.23);
float fair_line(float x,float center,float radius,float aa) {
	return 1.-smoothstep(radius-aa,radius+aa,abs(x-center));
}
vec3 fair_rose(vec2 v,float radius,float pix,vec3 base){
	vec2 b=v*(1./radius);
	float r=length(b);
	float a=clamp(pix/radius,.0001,.082);
	vec2 m=abs(b);
	vec2 q=vec2(max(m.x,m.y),min(m.x,m.y));
	float cardinal=q.x+q.y*2.4;
	float diagonal=dot(q,vec2(2.0,-.61));
	float star=min(cardinal,diagonal*1.18);
	vec3 c=mix(FAIR_BONE,base,1.-smoothstep(.977-a,1.+a,r));
	c=mix(c,FAIR_GILT,fair_line(r,.892,.035,a));
	c=mix(c,FAIR_EDGE,fair_line(r,.781,.047,a));
	c=mix(c,FAIR_GILT,1.-smoothstep(.712-a,.712+a,star));
	c=mix(c,FAIR_EDGE,1.-smoothstep(.548-a,.548+a,cardinal));
	c=mix(c,FAIR_BLUE,1.-smoothstep(.136-a,.136+a,r));
	return mix(c,FAIR_GILT,1.-smoothstep(.077-a,.077+a,r));
}
vec3 fair_dial(vec2 b,float radius,float pix,vec3 base){
	float r=length(b);
	b*=1./radius;
	float a=clamp(pix/radius,.00012,.08);
	r/=radius;
	float angle=atan(b.y,b.x+.00001)*(1./TAU);
	vec3 c=FAIR_BONE;
	if(r>.67){
		float clock=fract(angle*36.+.5)-.5;
		vec2 tile=abs(vec2(r-.79,clock*.139));
		float dot_d=abs(fract(angle*12.+.5)-.5);
		vec2 tick=vec2(r-.916,clock*.16);
		c=mix(c,FAIR_BLUE,fair_line(r,.989,.017,a));
		c=mix(c,base,fair_line(r,.915,.044,a));
		c=mix(c,FAIR_GILT,fair_line(r,.851,.009,a));
		c=mix(c,FAIR_TIDE,fair_line(r,.727,.014,a));
		c=mix(c,fract(angle*18.+.25)>.5 ? base : FAIR_GILT,1.-smoothstep(.043-a,.043+a,tile.x+tile.y));
		c=mix(c,FAIR_EDGE,1.-smoothstep(.021-a,.021+a,tile.x+tile.y));
		float mark=dot_d>.137 ? length(tick)*1.72 : dot(abs(tick),vec2(1.05,1.25));
		c=mix(c,FAIR_EDGE,1.-smoothstep(.022-a,.022+a,mark));
	} else if(r>.319) {
		float delta=abs(fract(angle*16.+.5)-.5);
		float d=abs(fract(angle*32.+.5)-.5);
		c=mix(FAIR_EDGE,FAIR_MINT,fair_line(r,.602,.056,a));
		c=mix(c,FAIR_GILT,fair_line(r,.656,.0065,a));
		c=mix(c,FAIR_EDGE,1.-smoothstep(.017-a,.017+a,length(vec2(r-.607,d*.117))));
		float tip=r+delta*.394;
		c=mix(c,base,1.-smoothstep(.578-a,.578+a,tip));
		c=mix(c,FAIR_GILT,1.-smoothstep(.55-a,.55+a,tip));
		c=mix(c,FAIR_BONE,1.-smoothstep(.479-a,.479+a,tip));
		c=mix(c,FAIR_BLUE,fair_line(r,.36,.009,a));
	} else {
		c=fair_rose(b,.315,a,FAIR_MINT);
	}
	return c;
}
// Geometry of the swept paths from CU. No UV changes on the actuated rides or railings.
vec3 fair_close(vec3 wp,float pix,vec3 source){
	vec2 p=wp.xz;
	if (wp.y>6.245){
		vec2 q=p-vec2(1540.,-365.5);
		if(length(q)<30.07){return fair_dial(q,30.,pix,FAIR_RUST);}
		q=p-vec2(1470.,-580.);
		if(length(q)<26.07){return fair_dial(q,26.,pix,FAIR_BLUE);}
		q=p-vec2(1446.,-440.5);
		if(length(q)<20.07){return fair_dial(q,20.,pix,FAIR_MINT);}
		q=p-vec2(1736.,-410.5);
		if(length(q)<18.07){return fair_dial(q,18.,pix,FAIR_BLUE);}
		q=p-vec2(1540.,-304.5);
		if(length(q)<12.07){return fair_dial(q,12.,pix,FAIR_RUST);}
		vec2 e=(p-vec2(1564.,-448.))/vec2(150.,125.);
		float rr=length(e);
		float t=atan(e.y,e.x+.0001);
		float d=abs(rr-1.)/max(.002,length(e/vec2(150.,125.)) / max(rr,.001));
		float along=t*138.;
		if(p.y> -337.8 && p.y< -283.2 && abs(p.x-1560.)<d){d=abs(p.x-1560.);along=-p.y-283.5;}
		if(p.x>1451.9 && p.x<1676. && abs(p.y+365.5)<d){d=abs(p.y+365.5);along=p.x<1540. ? 1512.-p.x : p.x-1568.;}
		if(p.y> -570.6 && p.y< -393.2 && abs(p.x-1540.)<d){d=abs(p.x-1540.);along=-p.y-393.5;}
		if(p.y> -474.3 && p.y< -369.2 && abs(p.x-1587.)<d){d=abs(p.x-1587.);along=-p.y-369.5;}
		float mark=mod(along-9.37+12.33,24.659)-12.33;
		if(length(vec2(d,mark))<2.){return fair_rose(vec2(d,mark),1.923,pix,FAIR_MINT);}
		vec3 c=mix(FAIR_BONE,FAIR_BLUE,fair_line(d,4.383,.151,pix));
		c=mix(c,FAIR_MINT,fair_line(d,3.616,.325,pix));
		c=mix(c,FAIR_GILT,fair_line(d,2.951,.096,pix));
		c=mix(c,FAIR_EDGE,fair_line(d,3.158,.059,pix));
		float x=abs(mod(along-2.+1.2815,2.563)-1.2815);
		c=mix(c,FAIR_EDGE,1.-smoothstep(.22-pix,.22+pix,x+abs(d-3.616)));
		return c;
	}
	vec2 q=p-vec2(1560.,-275.4);
	if(length(q)<5.68){return fair_rose(q,5.618,pix,FAIR_BLUE);}
	q=p-vec2(1511.,-293.5);
	if(length(q)<5.68){return fair_rose(q,5.618,pix,FAIR_BLUE);}
	q=p-vec2(1660.,-367.5);
	if(length(q)<5.68){return fair_rose(q,5.618,pix,FAIR_BLUE);}
	vec2 u=abs(p-vec2(1510.,-293.));
	float d=min(70.-u.x,9.-u.y);
	u=abs(p-vec2(1560.,-278.4));
	d=max(d,min(7.5-u.x,17.6-u.y));
	u=abs(p-vec2(1660.,-375.));
	d=max(d,min(12.-u.x,40.-u.y));
	if(d<-.68){return source;}
	vec3 c=mix(FAIR_BONE,FAIR_BLUE,fair_line(d,.186,.189,pix));
	c=mix(c,FAIR_MINT,fair_line(d,.854,.347,pix));
	c=mix(c,FAIR_GILT,fair_line(d,1.481,.096,pix));
	return c;
}
// Paved paths and the real island lawn share a light field. Layers are baked from
// CU geometry and CL routes, never projected on elevated road decks or ride parts.
void meridian(inout vec3 albedo,inout vec3 lamps,inout HbFace surface,vec3 pos,float layer,float phase){
	vec2 local=pos.xz-vec2(1340.,-650.);
	vec2 scale=vec2(1./580.,1./900.);
	vec4 light=textureGrad(hb_isle,vec3(local*scale,0.),surface.dx*scale,surface.dy*scale);
	float cover=light.r;
	float roll=smoothstep(.189,.883,light.g);
	bool lawn=abs(layer-16.)<.25;
	bool walk=abs(layer-25.)<.25;
	if(lawn){
		vec3 deep=vec3(.80,.90,.88);
		vec3 sun=vec3(1.02,1.01,.98);
		albedo*=mix(deep,sun,roll)*mix(vec3(1.),vec3(.88,.93,.92),cover);
		surface.grit=.953;
	} else if (layer<.5){
		albedo*=.97+.05*roll;
	} else {
		albedo*=mix(vec3(.96,.97,.985),vec3(1.),roll);
	}
	if(local.y<397. && local.x<429. && (lawn || walk)){
		vec4 inlay=textureGrad(hb_isle,vec3(local/512.,1.),surface.dx/512.,surface.dy/512.);
		float paved=lawn ? smoothstep(.42,.619,inlay.a) : 1.;
		if(paved>.01){
			// Offset each course of limestone pavers, with a finer square mosaic over the coloured inlay.
			// Optical near field, anti-aliased in metres. Beyond the readable band the
			// mip chain takes over, including on very shallow viewing angles.
			float pixel=clamp(.615*max(length(surface.dx),length(surface.dy)),.002,.332);
			float read=1.-smoothstep(41.,82.,surface.distance_m);
			if(read>.001 && walk) {
				inlay.rgb=mix(inlay.rgb,fair_close(pos,pixel,inlay.rgb),read);
			}
			float accent=clamp((max(inlay.b,inlay.r)-min(inlay.g,min(inlay.b,inlay.r))-.17)*2.,.0,1.);
			vec2 sizes=vec2(2.247,3.75);
			vec2 aa=(abs(surface.dx)+abs(surface.dy))*sizes;
			vec2 tile=local*sizes;
			tile.x+=step(.5,fract(tile.y*.5))*.5;
			vec2 cell=floor(tile);
			float vary=fract(52.982*(fract(dot(cell,vec2(.06711,.005837)))));
			vec2 joint=abs(fract(tile)-.5);
			vec2 border=smoothstep(vec2(.464)-aa*.43,vec2(.49)+aa*.43,joint);
			float closeup=1.-smoothstep(.08,.25,max(aa.x,aa.y));
			float grout=mix(1.,1.-max(border.x,border.y)*.10,closeup);
			float tex=dot(albedo,vec3(.18,.663,.157));
			vec3 pastel=inlay.rgb*mix(.776+tex*.306, .728+tex*.397, accent);
			pastel*=grout*mix(1.,.98+.04*vary,closeup);
			albedo=mix(albedo,pastel,paved*.939);
		}
	}
	if(local.y>380. && (walk || lawn || abs(layer-3.)<.1 || abs(layer-2.)<.1)){
		vec2 at=local-vec2(0.,380.);
		vec2 inv=vec2(1./580.,1./520.);
		vec4 plaza=textureGrad(hb_isle,vec3(at*inv,2.),surface.dx*inv,surface.dy*inv);
		if(plaza.b>.04){
			float pixel=max(length(surface.dx),length(surface.dy));
			float edge=clamp(.147*pixel,.0046,.076);
			float path=smoothstep(.5-edge,.5+edge,plaza.g);
			float grass=lawn ? 1. : smoothstep(.504-edge,.504+edge,plaza.r);
			float grove=grass*(1.-path);
			float base=dot(albedo,vec3(.218,.663,.119));
			float value=clamp(.553+.641*base,.513,1.22);
			vec3 turf=mix(vec3(.46,.64,.30),vec3(.56,.72,.35),roll);
			vec3 cut=mix(vec3(.68,.71,.75),vec3(.82,.805,.77),.386+.34*roll);
			vec3 paver=mix(cut,vec3(.86,.82,.74),path);
			float fade=1.-smoothstep(.04,.16,pixel);
			vec2 tw=vec2(1.61,1.032);
			vec2 tile=abs(fract(at*tw)-.5);
			vec2 width=clamp((abs(surface.dx)+abs(surface.dy))*tw*.505,vec2(.003),vec2(.152));
			vec2 lines=smoothstep(vec2(.488)-width,vec2(.488)+width,tile);
			vec2 bands=abs(fract(at*.101)-.5);
			float strip=1.-smoothstep(.008,.022,min(bands.x,bands.y));
			float salt=fract(52.982*fract(dot(floor(at*tw),vec2(.06711,.005837))));
			paver*=1.-(.10*strip*(1.-path)+.12*max(lines.x,lines.y)+.03*(salt-.59))*fade;
			// Colour inlay, brass keyline and cut curb stay on the paved side.
			vec3 fitted=mix(paver,turf,grove);
			fitted=mix(fitted,vec3(.187,.394,.417),fair_line(plaza.g,.556,.057,edge));
			fitted=mix(fitted,vec3(.97,.716,.298),fair_line(plaza.g,.637,.014,edge));
			float border=fair_line(plaza.r,.462,.036,edge)*(1.-smoothstep(.37,.49,plaza.g));
			fitted=mix(fitted,vec3(.268,.37,.377),border);
			value=mix(value,.975+.049*roll,.602*grove);
			albedo=mix(albedo,fitted*value,plaza.b*.962);
			surface.grit=mix(surface.grit,.94,grove);
		}
		if(!lawn) {
			// 图里存的是到盲道边的带符号距离（0.391 每米），边只虚一个像素，近看不糊
			float soft=max(.02,.7*max(length(surface.dx),length(surface.dy)));
			float line=smoothstep(-soft,soft,(plaza.a-.535)/.391);
			float pit=abs(fract((pos.x+pos.z)*18.2)-.5);
			float near_line=1.-smoothstep(5.,14.,surface.distance_m);
			albedo=mix(albedo,vec3(.93,.745,.27)*(1.-near_line*pit*.16),line);
		}
	}
	albedo*=vec3(1.)-vec3(.24,.20,.13)*cover;
	vec3 warm=vec3(1.,.662,.36)*light.b+vec3(.29,.692,1.)*light.a;
	lamps+=albedo*warm*phase*(1.-.42*cover)*.52;      // SCN-12：地面调亮了，灯光份额压回来
}
#endif
// 受光段放在前面：手机档要在片元末尾接自己算的环境光和雾，片元得是最后一个函数
#define CEL_CAST (v_l>189. ? 0. : 1.)
#include "res://shaders/city/hb_sun.gdshaderinc"
void vertex() {
	v_l = UV2.x;
	v_c = COLOR;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	HbFace finish=hb_face(v_w,NORMAL,mat3(INV_VIEW_MATRIX),length(VERTEX));
	vec3 px_fit=dFdx(VERTEX),py_fit=dFdy(VERTEX);
	vec2 ux_fit=dFdx(UV),uy_fit=dFdy(UV);
	vec3 c = v_c.rgb;
	vec3 spill = vec3(0.);
	float e = 1.0 - v_c.a;
	float dim = alb;
	if (v_l > 189.0) {
		c *= 1.0;
	} else if (v_l > 186.0) {
		// 道路和集合住宅的长焦投影，保留同一套线性化和夜间窗光。
		vec4 portrait=textureGrad(hb_incline,UV,ux_fit,uy_fit);
		c=portrait.rgb;
		e=1.-portrait.a;
		finish.grit=.844;
	} else if (v_l > 185.0) {
		c=textureGrad(surf,vec3(UV,26.),ux_fit,uy_fit).rgb*vec3(1.,.971,.947)*UV2.y;
		e=0.;
		finish.grit=.9;
	} else if (v_l > 180.0) {
		float s = fract((UV.x + UV.y) * 1.6);
		float aw = clamp(fwidth((UV.x + UV.y) * 1.6), 0.001, 0.5);
		c = mix(vec3(0.97, 0.74, 0.10), vec3(0.13, 0.13, 0.16), smoothstep(0.5 - aw, 0.5 + aw, s) * (1.0 - smoothstep(1.0 - aw, 1.0, s)));
	} else if (v_l > 100.5) {
		c *= hb_machi_page(UV,4.,ux_fit,uy_fit);
	} else if (v_l > 99.0) {
		c *= hb_machi_page(UV,0.,ux_fit,uy_fit);
	} else if (v_l > -0.5) {
		float l = floor(v_l + 0.5);
		bool g = l < 5.5 || (l > 15.5 && l < 17.5) || (l > 24.5 && l < 25.5);      // 地面层
		if (g) {finish.grit=.92; dim=1.;}      // 地面和 city_ground 一样亮，兼容档不另压
		if (hb_stock && l==0. && v_c.r<.82) {
			// 世界坐标连续，铺装底色与线漆、花瓣分开。SCN-12：顶点里烘的暗只留一半
			c=hb_asphalt(finish)*(.5+v_c.r*.8333);
		} else if (hb_stock && l==0.) {
			// 线漆是纯色，不带沥青的颗粒
			c=mix(vec3(.93,.745,.27),vec3(.885,.89,.885),smoothstep(.4,.8,v_c.b))*v_c.r;
		} else {
			int slot=int(l)+20;
			if (g) {c=mix(c,vec3(1.),.4);}      // 贴图已经是成品颜色，顶点色只留一点深浅
#ifdef HB_LITE
			c*=texture(surf,vec3(UV,float(slot))).rgb;
#else
			c*=textureGrad(surf,vec3(UV,float(slot)),ux_fit,uy_fit).rgb;
#endif
			if (!g) {hb_fit(finish,slot,NORMAL,px_fit,py_fit,UV,ux_fit,uy_fit);}
		}
		if (g) {
			if (e > 0.02) {
				vec4 p = texture(petal, v_w.xz * 0.42);
				float far = smoothstep(0.02, 0.10, fwidth(v_w.x) + fwidth(v_w.z));
				float on = p.a * step(p.g, e * 1.02);
				on = mix(smoothstep(0.35, 0.65, on), e * 0.45, far);
				c = mix(c, mix(vec3(0.93, 0.70, 0.82), vec3(1.0, 0.90, 0.95), p.r), on);
			}
#ifdef MC_ISLE
			if(hb_isle_on && v_w.x>1340. && v_w.x<1920. && v_w.z> -650. && v_w.z<250. && v_w.y>=5.99 && v_w.y<6.30){
				meridian(c,spill,finish,v_w,l,night);
			}
#endif
			e = 0.0;
		}
	}
	if(v_l<-.5 && e<.03){hb_dress(finish,c,hb_enamel(c),1.54,.039,.82);}
	NORMAL=hb_polish(NORMAL,finish);
	bool asphalt=hb_stock && (v_l==0. || v_l==1.);
	vec3 tar_light=vec3(0.);
	if (asphalt) {
		if (hb_center_on>.5) {tar_light=hb_curb_light(v_w,night,c);}
		c*=1.-.05*hb_rain-.33*smoothstep(.45,1.,night);
	}
	c = srgb_in ? pow(clamp(c, vec3(0.0), vec3(1.0)), vec3(2.2)) : clamp(c, vec3(0.0), vec3(1.0));
	ALBEDO = c * dim * (1.0 - min(e, 1.0) * 0.4);
	EMISSION = c * e * glow + (srgb_in ? pow(max(spill,vec3(0.)),vec3(1.74)) : spill*.697);
	EMISSION+=ALBEDO*tar_light;
	ROUGHNESS = finish.grit;      // SCN-13：下雨的路面只压暗、不反光
	METALLIC=finish.alloy*.32;
	SPECULAR = asphalt ? .046 : v_l>180. || e>.4 ? .0 : min(.37,.77*(1.-finish.grit));
	HB_CAP
}
