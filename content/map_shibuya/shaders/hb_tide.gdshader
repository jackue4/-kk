// 海岸電鉄。五节各自沿轨；每列车使用一份合并网格和一份关节数据。
shader_type spatial;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define CEL_BAND
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"

uniform sampler2DArray tide : filter_linear_mipmap_anisotropic,repeat_disable;
uniform mat4 leading;
uniform mat4 first_deck;
uniform mat4 aft_deck;
uniform mat4 trailing;
uniform float destination=0.;
uniform float platform_open=0.;
uniform float night=0.;
uniform float rain=0.;
uniform vec3 haze=vec3(.665,.84,.985);
uniform float face_hour=12.;
varying flat float key;
varying flat float summer;
varying vec3 local;
varying vec3 colour;
varying vec3 world;
varying vec3 axis_x;
varying vec3 axis_y;
varying vec3 axis_z;
void vertex() {
	local=VERTEX;
	summer=fract(dot(floor(MODEL_MATRIX[3].xz*5.1),vec2(.33172,.71056)));
	int segment=int(UV2.x)/512;
	key=UV2.x-float(segment)*512.;
	highp float pigment=UV2.y;
	highp float r=floor(pigment/65536.);
	highp float g=floor((pigment-r*65536.)/256.);
	colour=vec3(r,g,pigment-r*65536.-g*256.)/255.;
	mat4 wheel=mat4(1.);
	if(segment==1) {wheel=leading;}
	else if(segment==2) {wheel=first_deck;}
	else if(segment==4) {wheel=aft_deck;}
	else if(segment==5) {wheel=trailing;}
	if(segment==8) {
		vec4 bed=(round(INSTANCE_CUSTOM*255.)-vec4(127.))/vec4(88.,320.,320.,1024.);
		VERTEX.y+=(local.x<0. ? bed.y:bed.z)+local.z*bed.w;
		VERTEX.z+=bed.x;
		NORMAL.z-=bed.w*NORMAL.y;
	}
	if(segment==7 && MODEL_MATRIX[3].x>1040.) {
		float near=1.-smoothstep(90.,420.,distance(MODEL_MATRIX[3].xz,CAMERA_POSITION_WORLD.xz));
		float heel=.0175*sin(1.379*TIME+summer*5.)*near;
		mat2 tilt=mat2(vec2(cos(heel),sin(heel)),vec2(-sin(heel),cos(heel)));
		VERTEX.xy=tilt*VERTEX.xy;
		NORMAL.xy=tilt*NORMAL.xy;
		// Same near-shore tide period as co_sea. Offset is in local boat space.
		VERTEX.y+=.091*near*sin(TIME*.55)/max(length(MODEL_MATRIX[1].xyz),.25);
	}
	if(key==115.) {
		float t=clamp(UV.x*1.396,.0,1.);
		float sway=sin(TIME*1.77+MODEL_MATRIX[3].x*.194+local.z*.673+local.x*.487)*.121;
		VERTEX.y+=t*t*sway;
		VERTEX.x+=t*t*(.083+sway);
	}
	if(key==112.) {
		VERTEX.z+=sign(local.z)*1.023*platform_open;
	}
	VERTEX=(wheel*vec4(VERTEX,1.)).xyz;
	NORMAL=mat3(wheel)*NORMAL;
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	mat3 turn=transpose(mat3(MODEL_MATRIX*wheel));
	axis_x=turn[0];
	axis_y=turn[1];
	axis_z=turn[2];
}
vec3 to_output(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(vec3(.0),c),vec3(2.2));
#endif
}
float bead(float x,float band,float footprint) {
	float w=max(.01,footprint);
	return clamp((band-abs(fract(x+.5)-.5))/w+.5,0.,min(1.,band*2./w));
}
float hand(vec2 q,float angle,float reach,float width) {
	vec2 dir=vec2(sin(angle),-cos(angle));
	float d=length(q-dir*clamp(dot(q,dir),-.054,reach));
	return 1.-smoothstep(width*.67,width*1.23,d);
}
void fragment() {
	mat3 undo=mat3(axis_x,axis_y,axis_z)*mat3(INV_VIEW_MATRIX);
	HbFace surface=hb_face(local,NORMAL,undo,length(VERTEX));
	vec3 c=colour;
	vec3 lit=vec3(.0);
	float glass=.0;
	int id=int(key+.5);
	vec2 dx=dFdx(UV);
	vec2 dy=dFdy(UV);
	vec3 dd=fwidth(local);
	float metal=0.;
	float coat=.0;
	if(id==115) {
		vec4 spray=textureGrad(tide,vec3(UV,3.),dx,dy);
		if(spray.a<.32){discard;}
		float sunlit=clamp((local.y-5.15)*.317,.0,1.);
		c*=spray.rgb*mix(vec3(.74,.86,.76),vec3(1.14,1.10,1.02),sunlit);
		lit=c*(.061+.098*sunlit)*(1.-night);
	} else if(id==116) {
		if(c.b-c.r>.14) {
			c=mix(c,summer>.584?vec3(.03,.399,.374):vec3(.706,.175,.137),.83*smoothstep(.64,.92,summer));
		}
		hb_dress(surface,c,54,1.462,.096,.717);
		metal=.246;
		coat=.524;
	} else if(id==124 || id==118) {
		vec3 accent=summer>.7 ? vec3(.77,.247,.142) : (summer>.31 ? vec3(.068,.413,.536) : vec3(.139,.557,.41));
		float stripe=1.-smoothstep(.019,.023,abs(UV.y-.881));
		stripe+=1.-smoothstep(.007,.012,abs(UV.y-.93));
		c=mix(vec3(.991,.914,.771),accent,stripe);
		if(id==118) {
			vec2 xy=vec2(.5+(UV.x-.5)*UV.y*1.167,(UV.y-.25)*1.515);
			vec2 st=(vec2(629.4,542.4)+clamp(xy,vec2(.0),vec2(1.))*vec2(381.2,471.2))/1024.;
			vec3 ink=textureGrad(tide,vec3(st,3.),dx*vec2(.403,.701),dy*vec2(.403,.701)).rgb;
			float amount=1.-smoothstep(.714,.833,min(ink.r,min(ink.g,ink.b)));
			c=mix(c,ink,amount*step(.317,UV.y)*step(UV.y,.808));
		} else {
			c=mix(c,accent,1.-smoothstep(.0,.658,UV.y));
			c=mix(c,accent,.84*(1.-smoothstep(.014,.021,abs(UV.y-.353))));
		}
		hb_dress(surface,c,47,1.317,.027,.413);
		lit=c*(.113-.107*night);
	} else if(id==122) {
		{
			vec3 dye=summer<.24 ? vec3(.91,.278,.208) : (summer<.53 ? vec3(.064,.631,.638):(summer<.766 ? vec3(.974,.667,.189):vec3(.156,.463,.735)));
			c=dye;
			if(abs(local.x)<1.56 && local.y<1.) {
				c=mix(dye,vec3(.991,.91,.766),.794*bead(local.x*9.81,.215,dd.x*9.81));
			}
		}
		hb_dress(surface,c,47,1.926,.084,.485);
		lit=c*(.121-.116*night);
	} else if(id==119) {
		float band=1.-smoothstep(.02,.13,abs(local.y-1.19-.23*(local.x+local.z)));
		c=mix(vec3(.18,.36,.50),c,.491+.276*band);
		glass=.82;
		coat=.59;
		lit=c*night*.58;
	} else if(id==121) {
		vec3 bottles=textureGrad(tide,vec3(UV,3.),dx,dy).rgb;
		if(colour.r<.5) {bottles=mix(bottles,bottles.bgr,.85*smoothstep(.116,.26,bottles.r-bottles.b));}
		c=bottles;
		glass=.145;
		coat=.447;
		lit=c*(.075+1.17*night)*(1.-smoothstep(223.,274.,UV.y*1024.));
	} else if(id==123) {
		float slice=local.y*5.46+.104*sin((local.x+local.z)*17.);
		float ring=bead(slice,.071,dd.y*5.46);
		c*=mix(.81,1.064,fract(slice))-.294*ring;
		hb_dress(surface,c,33,2.174,.287,.763);
	} else if(id==112 || id==113) {
		vec4 dye=textureGrad(tide,vec3(UV,3.),dx,dy);
		if(dye.a<.461){discard;}
		c*=dye.rgb;
		metal=id==112?.207:.0;
	} else if(id==100 || id==101 || id==102 || id==103 || id==104 || id==107 || id==111 || id==114 || (id>=90 && id<=93)) {
		int layer=id==114 ? 3 : id>=100 ? (id==100 ? 0 : (id==111 ? 2:1)) : (id-90);
		vec2 at=UV;
		if(id==102) {
			if(platform_open>.5 && at.x<137./1024.) {
				at+=vec2(373.,685.)/1024.;
			} else {at.y+=destination*(111./1024.);}
		}
		vec4 dye=textureGrad(tide,vec3(at,float(layer)),dx,dy);
		c*=dye.rgb;
		if(id==100) {
			glass=clamp((dye.a-.035)*1.09,.0,1.);
			hb_dress(surface,c,43,2.382,.007,.72*(1.-glass));
			coat=.44;
			metal=.257;
			lit+=glass*night*mix(c,vec3(1.,.666,.344),.437)*vec3(.867,.763,.618);
		} else if(id==103 || id==104 || id==107) {
			if(dye.a<.38){discard;}
			if(id==103) {lit=c*(.307+1.28*night);}
			if(id==104) {c*=vec3(.947,.281,.196);lit=c*(.203+night);}
			metal=.41;
			coat=.846;
		} else if(id==102 || id==111 || id==114) {
			lit=c*(.37+.76*night);
			coat=.32;
		} else {
			hb_dress(surface,c,id==92?46:54,1.95,.014,.512);
			metal=id==92?.184:.377;
			if(id==101) {
				lit=c*night*.536;
				coat=.285;
			}
		}
	} else if(id==105) {
		float duct=bead(local.x*6.89,.119,dd.x*6.89);
		hb_dress(surface,c,54,2.37,.106,.908);
		c*=.804+.192*duct;
		metal=.47;
	} else if(id==106) {
		float pl=local.z*5.7;
		float knot=bead(pl,.046,dd.z*5.7);
		float band=bead(local.x*.753,.011,dd.x*.753);
		hb_dress(surface,c,35,1.943,.103,.885);
		c*=.932+.098*fract(floor(pl)*.743)-.36*max(band,knot);
		c*=.74+.26*(1.-smoothstep(.53,1.35,abs(local.x)));
	} else if(id==108 || id==109) {
		lit=c*(.253+night*1.086);
		coat=.16;
	} else if(id==120) {
		vec2 uv=(UV*1024.-vec2(190.,395.))/380.;
		vec4 dye=textureGrad(tide,vec3(UV,2.),dx,dy);
		if(length(uv)>.494){discard;}
		c=dye.rgb;
		float h=hand(uv,face_hour*TAU/12.,.208,.023);
		float m=hand(uv,face_hour*TAU,.331,.015);
		c=mix(c,vec3(.096,.192,.235),max(h,m));
		c=mix(c,vec3(.911,.28,.098),1.-smoothstep(.024,.03,length(uv)));
		lit=c*(.219+night*.905);
		coat=.311;
	} else {
		int slot=id>0 && id<64?id:hb_enamel(c);
		hb_dress(surface,c,slot,hb_course(slot),.079,.783);
		if(slot>=38) {metal=.373;coat=.25;}
	}
	if(glass+coat>.017) {
		vec3 n=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		vec3 v=normalize(world-CAMERA_POSITION_WORLD);
		vec3 d=reflect(v,n);
		float rim=pow(1.-clamp(-dot(n,v),0.,1.),2.8);
		vec3 sky=mix(haze,vec3(.30,.60,.90),smoothstep(.0,.64,d.y));
		vec3 road=mix(vec3(.42,.56,.68),vec3(.53,.66,.74),smoothstep(-.79,-.02,d.y));
		vec3 refl=mix(road,sky,smoothstep(-.05,.12,d.y));
		float flux=1.-smoothstep(.0,.112,abs(d.y-.24));
		refl+=vec3(.118,.094,.062)*flux;
		refl*=1.-.5*night;
		float fresnel=min(.774,glass*(.336+.476*rim)+coat*(.027+.238*rim));
		c=mix(c,refl,fresnel);
		lit+=refl*fresnel*mix(.3,.064,night);
	}
	ALBEDO=to_output(clamp(c,vec3(.0),vec3(1.)));
	EMISSION=to_output(lit);
	NORMAL=hb_polish(NORMAL,surface);
	ROUGHNESS=mix(surface.grit,.214,max(glass,coat))*(1.-rain*.23*max(glass,coat));      // SCN-13：雨天只有玻璃和漆面更亮
	METALLIC=.274*max(metal,surface.alloy);
	SPECULAR=.053;
	HB_CAP
}
