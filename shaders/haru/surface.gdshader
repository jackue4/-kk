// MC-01 顶点数据沿用原层号。新增 130 玻璃，131 金属，132 杉木，133 砂浆。
// 几何未烘切线，依据导数恢复局部基。色图原始 sRGB，材质为线性数据 RG 切线法线、B 粗糙度。
shader_type spatial;
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/city_harbor/cloud_chart.gdshaderinc"
#include "res://shaders/haru/zone.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
#include "res://shaders/city/hb_fit.gdshaderinc"
#include "res://shaders/city/hb_center.gdshaderinc"
#include "res://shaders/city/hb_tar.gdshaderinc"
uniform float hb_rain=0.;
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shaders/city_machi/mc_page.gdshaderinc"
uniform sampler2D petal : filter_linear_mipmap, repeat_enable;
uniform sampler2D sky_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D street_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D shop_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform float glow = 1.0;
uniform float night = 0.0;
varying flat float layer;
varying vec3 world;
varying float weight;
varying float gloss;
varying float conductor;

void vertex(){
	layer = floor(UV2.x + 0.5);
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	HbFace finish=hb_face(world,NORMAL,mat3(INV_VIEW_MATRIX),length(VERTEX));
	vec3 px_fit=dFdx(VERTEX),py_fit=dFdy(VERTEX);
	vec2 ux_fit=dFdx(UV),uy_fit=dFdy(UV);
	float l = layer;
	weight = haru_strip(world.xz);
	vec3 c = COLOR.rgb;
	float e = 1.0 - COLOR.a;
	float rough = 0.85;
	float dim = alb;
	float ao = 1.0;
	conductor = 0.0;
	vec3 bounce = vec3(0.0);
	float dist = length(VERTEX);
	bool alloy = l == 14.0 || l == 23.0 || l == 26.0 || l == 131.0;
	bool solid = l >= 0.0 && l < 28.0;
	bool road = l == 0.0 || l == 1.0;
	bool ground = solid && (l < 6.0 || l == 16.0 || l == 17.0 || l == 25.0);
	vec3 street = vec3(0.0,0.5,1.0);
	if(ground && weight>0.001) street = texture(street_map,(world.xz-vec2(-32.0,256.0))/vec2(128.0,208.0)).rgb;
	if (l == 130.0){
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.0)).xyz;
		vec2 q = hb_cloud_chart(r);
		vec3 clouds = textureLod(sky_map,q,1.6).rgb;
		vec3 sky = mix(vec3(.71,.81,.94),vec3(.149,.472,.802),smoothstep(-.02,.5,r.y));
		sky = mix(sky, mix(vec3(.39,.53,.67),vec3(.98,.964,.942),clouds.g), clouds.r*smoothstep(0.,.15,r.y));
		float fresnel = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0),4.0);
		// 玻璃内面留暖色，下沿压暗，横梁下的反光渐失。
		vec2 frame = min(UV,1.0-UV);
		ao = 0.68 + 0.32*smoothstep(0.01,0.12,min(frame.x,frame.y));
		c *= vec3(0.45,0.49,0.55) * (0.7+0.36*UV.y);
		bounce = mix(vec3(0.17,0.22,0.29),sky,smoothstep(-0.12,0.56,r.y)) * (0.54+0.39*fresnel) * (1.0-0.8*night) * ao;
		rough = 0.17;
	} else if (l>=134.0 && l<=137.0) {
		vec2 offset = vec2(mod(l-134.0,2.0),floor((l-134.0)*0.5));
		c *= texture(shop_map,(offset+clamp(UV,vec2(0.01),vec2(0.99)))*0.5).rgb;
		rough = 0.32;
	} else if (l > 189.0){
		// 路标漆和无光实色
		if(c.r > 0.83 && c.g>0.6 && c.b < 0.23) c=mix(c,vec3(0.93,0.745,0.27),weight*0.7);
	} else if (l>180.0){
		float s = fract((UV.x+UV.y)*1.6);
		float a = clamp(fwidth((UV.x+UV.y)*1.6),0.001,0.5);
		c = mix(vec3(0.97,0.74,0.10),vec3(0.13,0.13,0.16),smoothstep(0.5-a,0.5+a,s)*(1.0-smoothstep(1.0-a,1.0,s)));
	} else if (l == 101.0){
		c *= hb_machi_page(UV,4.,ux_fit,uy_fit);
	} else if (l == 100.0){
		c *= hb_machi_page(UV,0.,ux_fit,uy_fit);
	} else if(solid || l==132.0 || l==133.0){
		if(ground) {finish.grit=.92; dim=1.;}
		if(solid) {
			if (hb_stock && l==0. && COLOR.r<.82) {
				// 世界坐标连续，铺装底色与线漆、花瓣分开。SCN-12：和 mc_surf 同一套，顶点里烘的暗只留一半
				c=hb_asphalt(finish)*(.5+COLOR.r*.8333);
			} else if (hb_stock && l==0.) {
				c=mix(vec3(.93,.745,.27),vec3(.885,.89,.885),smoothstep(.4,.8,COLOR.b))*COLOR.r;
			} else {
				int slot=int(l)+20;
				if (ground) {c=mix(c,vec3(1.),.4);}
				c*=textureGrad(surf,vec3(UV,float(slot)),ux_fit,uy_fit).rgb;
				if (!ground) {hb_fit(finish,slot,NORMAL,px_fit,py_fit,UV,ux_fit,uy_fit);}
			}
		}
		if(hb_stock) {
			// 新材质保留主坡地面的遮蔽、花瓣、老店的室内与玻璃。
			if(l==132. || l==133.) { hb_dress(finish,c,l==132.?33:46,2.15,.28,.95); }
			rough=finish.grit;
		}
		if(ground){
			float close_occlusion = street.r*weight;
			c *= 1.0-close_occlusion*0.15;
			ao *= 1.0-close_occlusion*0.22;
			if(e>0.02){
				float tuft = sin(world.z*3.9+world.x)*cos(world.x*1.7-world.z*0.45);
				float scatter = clamp(e*(1.0+weight*(0.35+tuft*0.61)),0.0,1.0);
				vec2 drift = vec2(0.006,0.0018)*sin(TIME*1.65+world.z*0.85)*weight;
				vec4 p = texture(petal,world.xz*0.42+drift);
				float f = smoothstep(0.02,0.10,fwidth(world.x)+fwidth(world.z));
				float on = mix(smoothstep(0.35,0.65,p.a*step(p.g,scatter)),scatter*0.42,f);
				vec3 petal_color = mix(vec3(0.93,0.70,0.82),vec3(1.0,0.90,0.95),p.r);
				if(street.b < 0.36 && p.g < 0.68) petal_color=mix(vec3(0.49,0.47,0.18),vec3(0.89,0.76,0.36),p.r);
				c = mix(c,petal_color,on);
			}
			e = 0.0;
		}
	}
	if(l==131.) { hb_dress(finish,c,54,1.48,.13,.76); }
	if(l<-.5 && e<.03) {hb_dress(finish,c,hb_enamel(c),1.6,.043,.76);}
	NORMAL=hb_polish(NORMAL,finish);
	if (alloy){
		conductor = l==131.0 ? 0.72 : 0.38;
		rough = l==131.0 ? 0.36 : 0.52;
		bounce = c*vec3(0.24,0.30,0.39)*weight*(1.0-0.8*night);
	}
	vec3 tar_light=vec3(0.);
	if (road && hb_stock) {
		if (hb_center_on>.5) {tar_light=hb_curb_light(world,night,c);}
		c*=1.-.05*hb_rain-.33*smoothstep(.45,1.,night);
		rough=finish.grit;      // SCN-13：下雨的路面只压暗、不反光
	}
	c = clamp(c,vec3(0.0),vec3(1.0));
	if(srgb_in){ c=pow(c,vec3(2.2)); bounce=pow(bounce,vec3(2.2)); }
	ALBEDO = c*dim*(1.0-min(e,1.0)*0.4);
	EMISSION = c*e*glow + bounce + ALBEDO*tar_light;
	AO = mix(1.0,ao,weight);
	ROUGHNESS = mix(finish.grit,rough,weight);
	METALLIC = mix(finish.alloy*.33,conductor,weight);
	SPECULAR = road ? .046 : 0.28*weight;
	gloss = 1.0-rough;
	HB_CAP
}
void light(){
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 lc=LIGHT_COLOR/(PI*PI);
#else
	vec3 lc=LIGHT_COLOR/PI;
#endif
	float d = dot(NORMAL,LIGHT);
	if(LIGHT_IS_DIRECTIONAL){
		float old = (layer>189.0?1.0:smoothstep(0.42,0.58,ATTENUATION))*smoothstep(0.0,0.16,d)*mix(0.72,1.04,clamp(d,0.0,1.0));
		float diffuse = (0.28+0.72*clamp(d,0.0,1.0))*smoothstep(-0.09,0.23,d);
		DIFFUSE_LIGHT += lc * mix(old,diffuse*ATTENUATION,weight);
		if (weight>0.0 && d>0.0){
			vec3 h = normalize(VIEW+LIGHT);
			float vh=clamp(dot(VIEW,h),0.0,1.0);
			float nh=clamp(dot(NORMAL,h),0.0,1.0);
			float a=max(0.065,ROUGHNESS*ROUGHNESS);
			float a2=a*a;
			float t=1.0+(a2-1.0)*nh*nh;
			float ggx=a2/max(PI*t*t,0.0001);
			vec3 f0=mix(vec3(0.036),ALBEDO,conductor);
			vec3 f=f0+(1.0-f0)*pow(1.0-vh,5.0);
			float vis=0.5/max(0.18,d+max(0.0,dot(NORMAL,VIEW)));
			SPECULAR_LIGHT += lc*ATTENUATION*weight*d*min(vec3(0.31),f*ggx*vis*(0.54+gloss));
		}
	}else{
		DIFFUSE_LIGHT += lc*ATTENUATION*clamp(d*0.5+0.5,0.0,1.0)*0.45;
	}
}
