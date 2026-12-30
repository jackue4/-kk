// Supplemental street walls use intact geometry in normal play. After a hit,
// DK swaps the affected tiles, moves upper storeys and clips the cut, as for HR.
render_mode depth_draw_opaque, cull_back;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define CEL_BAND
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
#include "res://shaders/city/hb_center.gdshaderinc"
#ifdef DK_HIDE
#include "res://shaders/destruct_kit/dk_hide.gdshaderinc"
#endif
#include "res://content/map_shibuya/shaders/hb_windows.gdshaderinc"
uniform sampler2DArray girders : filter_linear_mipmap_anisotropic, repeat_enable;
#ifndef DK_HIDE
uniform sampler2DArray tickets : filter_linear_mipmap_anisotropic, repeat_disable;
#endif
uniform sampler2D station : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray concert : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D festival : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D park_signs : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 hands = vec4(0.,-1.,0.,-1.);
uniform sampler2D market : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float night = 0.;
uniform float rain = 0.;
uniform vec3 haze = vec3(.61,.76,.88);
varying flat float tag;
varying vec3 dye;
varying vec3 wp;
varying vec3 wn;

void vertex(){
	highp float face_code = UV2.x;
	highp float b = floor(abs(face_code)*(1./128.));
	tag = sign(face_code)*(abs(face_code)-b*128.);
	highp float code = UV2.y;
	highp float r = floor(code*(1./65536.));
	highp float g = floor((code-r*65536.)*(1./256.));
	dye = vec3(r,g,code-r*65536.-g*256.)/255.;
#ifndef DK_HIDE
	if(face_code== -16.){
		// The folded vanes share one pivot. Rotate normals and geometry
		// together. Integer turns per TIME cycle avoid the rollover seam.
		vec3 pivot=vec3(UV.x,UV.y,-210.33);
		vec3 axis=vec3(.6,0.,.8);
		float phase=TIME*.331612558;
		float theta=phase+.115*sin(phase*3.);
		float sa=sin(theta);
		float ca=cos(theta);
		vec3 v=VERTEX-pivot;
		VERTEX=pivot+v*ca+cross(axis,v)*sa+axis*(dot(axis,v)*(1.-ca));
		NORMAL=NORMAL*ca+cross(axis,NORMAL)*sa+axis*(dot(axis,NORMAL)*(1.-ca));
	}
#endif
	wp = VERTEX;
	wn = NORMAL;
#ifdef DK_HIDE
	DK_HIDE_VERTEX(int(b),VERTEX,NORMAL)
#endif
}

vec2 cell_uv(float key,vec2 scale){
	return vec2(mod(key,scale.x),floor(key/scale.x))/scale;
}

vec3 screen_value(vec3 c){
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c,vec3(2.2));
#endif
}

// 68 to 91 are full-colour cinema sheets. The remaining stage and roof
// details use compact local coordinates and the same palette as the sign painter.
void hb_stage(inout vec3 c,inout float lamp,inout float polish,float slot,vec2 st,vec2 dx,vec2 dy,float time){
	vec2 p=st*2.-1.;
	float dist=length(p);
	float sharp=1.-smoothstep(.04,.25,length(dx)+length(dy));
	if(slot<91.5){
		c*=textureGrad(concert,vec3(st,slot-68.),dx,dy).rgb;
		lamp=.872;
		polish=.373;
	} else if(slot<92.5){
		// Spectrum analyser, with a smaller, slowly falling peak indicator.
		float band=floor(st.x*82.);
		float a=.45+.20*cos(band*.251+time*2.)+.141*sin(time*3.21-band*.456);
		a+=sin(band*6.1-time*4.)*.09;
		float row=floor((1.-st.y)*12.)/12.;
		vec3 col=mix(vec3(.142,.968,1.),vec3(1.,.177,.467),pow(row,.67));
		float edge=step(row,a)+step(abs(row-a-.142),.036);
		vec2 f=abs(fract(st*vec2(82.,12.))-.5);
		float gap=smoothstep(.401,.491,max(f.x,f.y));
		edge*=1.-gap*(1.-smoothstep(.003,.019,length(dx)+length(dy)));
		c=mix(vec3(.054,.082,.166),col,edge);
		lamp=edge*1.68;
	} else if(slot<93.5){
		// Grooved black vinyl with a rotating printed label and index mark.
		float a=atan(p.y,p.x+.00001);
		float ring=.62+.088*sharp*sin(dist*151.);
		float gloss=pow(abs(sin(2.*a+.31*sin(time*.5))),14.);
		vec3 disc=vec3(.128,.155,.207)*ring+gloss*vec3(.186,.16,.319);
		float turn=a-time*1.96;
		vec3 label_ink=mix(c,vec3(1.,.914,.756),step(0.,sin(turn*3.))*.48);
		float rim=step(.928,dist)+step(abs(dist-.32),.018);
		c=mix(disc,label_ink,1.-smoothstep(.284,.313,dist));
		c=mix(c,vec3(.992,.781,.338),rim);
		c*=smoothstep(.041,.054,dist);
		lamp=.26+rim*.86;
		polish=.24;
	} else if(slot<94.5){
		// HVAC rotor, mesh guard, housing and fasteners.
		float a=atan(p.y,p.x+.0001);
		float rotor=step(.009,sin(a*5.-dist*3.8+time*9.1));
		float grid=smoothstep(.343,.491,abs(fract(dist*8.)-.5));
		float bolts=length(abs(p)-.886);
		float inside=mix(.281,.525,rotor)*(.51+.47*dist);
		inside=mix(inside,.816,sharp*max(grid,1.-smoothstep(.043,.105,abs(sin(a*4.5)))));
		c*=mix(inside,.904,smoothstep(.891,.942,dist))*(1.-.622*step(bolts,.077));
		polish=.479;
	} else if(slot<95.5){
		vec2 cell=abs(fract(st*vec2(10.,6.))-.5);
		float bar=smoothstep(.458,.486,max(cell.x,cell.y));
		float frame=smoothstep(.93,.97,max(abs(p.x),abs(p.y)));
		c=mix(vec3(.15,.30,.46)+vec3(.15,.17,.20)*st.y,vec3(.79,.856,.902),max(frame,bar*sharp*.68));
		polish=.189;
	} else if(slot<96.5){
		// Service door, with a recessed inspection hatch and lock.
		vec2 b=abs(p+vec2(.0,.491));
		vec2 vent=abs(p-vec2(0.,.72));
		float ribs=smoothstep(.22,.463,abs(fract(st.y*34.)-.5));
		c*=1.-.37*step(.919,max(abs(p.x),abs(p.y)));
		c*=1.-(.297+.295*sharp*ribs)*step(max(vent.x,vent.y*4.8),.721);
		c=mix(c,vec3(.202,.245,.31),step(max(b.x,b.y*2.5),.584));
		if(length((p-vec2(.687,.047))*vec2(1.,1.9))<.097){c=vec3(.997,.843,.564);}
		polish=.54;
	} else if(slot<97.5){
		c*=.72+.26*sharp*smoothstep(.328,.44,abs(fract(st.y*14.)-.5));
		c*=.82+.14*step(.114,fract(st.x*4.));
		polish=.63;
	} else {
		float d=length(fract(st)-.5);
		float diode=1.-smoothstep(.132,.402,d);
		c=mix(vec3(.097,.09,.134),c,diode+.067);
		lamp=diode*2.36;
	}
}

void fragment(){
#ifdef DK_HIDE
	if (DK_HIDE_DISCARD){ discard; }
#endif
	HbFace material=hb_face(wp,NORMAL,mat3(INV_VIEW_MATRIX),length(VERTEX));
	vec3 c = dye;
	vec3 emission = vec3(0.);
	float r=.82;
	vec2 dx=dFdx(UV);
	vec2 dy=dFdy(UV);
	vec2 s=fract(UV);
	float lamp=0.;
	if(tag< -15.5) {
		hb_dress(material,c,54,1.654,.016,.52);
		emission=c*(.062+.21*night);
		r=.343;
	} else if(tag< -12.5) {
		// Keep the colours of the local club. Resolve the aggregate and
		// the fabric at different scales, with their own normal/roughness.
		bool hedge=tag< -14.5;
		bool fabric=tag< -13.5 && !hedge;
		int surface=hedge ? 55 : (fabric ? 47 : 1);
		hb_dress(material,c,surface,hedge?1.27:(fabric?.624:1.11),hedge?.19:.019,hedge?.91:(fabric?.704:.608));
		r=clamp(material.grit,.664,.95);
		if(fabric){emission=c*(.085+night*.109);}
	} else if(tag<-.5) {
		// Each drawing has its own repeat and mip chain. Long steelwork follows
		// local chainage. Only the weathering follows world space.
		int plate=int(-tag-.5);
		vec4 line=textureGrad(girders,vec3(UV,float(plate)),dx,dy);
		c*=line.rgb;
		bool metal=plate<2 || plate==3;
		int key=metal ? 54 : (plate==2 ? 2 : (plate==4 ? 15 : (plate==5 ? 10 : 54)));
		hb_dress(material,c,key,metal?2.25:1.73,.012,plate>5?.037:(plate==4?.577:.293));
		if(plate==1 && UV.y<.484) {
			vec3 sky=reflect(normalize(wp-INV_VIEW_MATRIX[3].xyz),wn);
			float fade=clamp(1.65*sky.y+.22,.0,1.);
			c=mix(c,vec3(.42,.66,.88),fade*.247+.044);
			emission=c*(.026+.036*night);
			r=.157;
			material.alloy=.63;
		} else {
			r=metal?.478:material.grit;
		}
		if(plate==3 || plate==1) {
			emission+=vec3(1.,.936,.763)*line.a*(.49+1.44*night);
		} else if(plate>=8) {
			emission=c*(.133+.194*night)+vec3(1.,.783,.471)*line.a*(.29+night*.67);
		} else if(plate>=6) {
			emission=c*(.267+.973*night);
		}
	} else if(tag>121.5) {
		if(tag<122.5) {
			c*=textureGrad(station,UV,dx,dy).rgb;
			lamp=.80;
		} else {
			bool beam=tag<123.5;
			vec2 start=beam?vec2(2.,514.):vec2(256.*(tag-124.)+2.,770.);
			vec2 f=beam?vec2(508.,252.):vec2(252.);
			vec2 tc=(start+s*f)/1024.;
			c*=textureGrad(station,tc,dx*f/1024.,dy*f/1024.).rgb;
			hb_dress(material,c,beam?42:12,3.24,.1,.53);
			r=beam?.57:.83;
		}
	} else if(tag>99.5) {
		vec2 size=vec2(128.);
		vec2 start=vec2(0.);
		if(tag<107.5){
			size=vec2(128.,512.);
			start.x=(tag-100.)*128.;
			lamp=.87;
		} else if(tag<113.5){
			size=vec2(512.,128.);
			start=vec2(mod(tag-108.,2.)*512.,512.+floor((tag-108.)*.5)*128.);
			lamp=.92;
		} else {
			start=vec2((tag-114.)*128.,896.);
			r=.53;
		}
		vec2 f=(size-4.)/1024.;
		vec2 tc=(start+2.)/1024.+s*f;
		vec3 panel=textureGrad(market,tc,dx*f,dy*f).rgb;
		// Dark anodized sheet is already painted in the atlas. Multiplying by
		// another dark tint crushes the grooves to black, especially on GL.
		if(abs(tag-119.)<.5 || abs(tag-121.)<.5) {
			c=.46*panel+.55*c+vec3(.039,.05,.057);
		} else if(abs(tag-115.)<.5) {
			c=panel*mix(vec3(1.),c,.45)+vec3(.027,.038,.046);
		} else {
			c*=panel;
		}
		if(abs(tag-117.)<.5) {
			c+=vec3(.084,.118,.151)*pow(clamp(1.-dot(NORMAL,VIEW),0.,1.),2.);
			r=.36;
		}
#ifndef DK_HIDE
	} else if(tag>98.5){
		if (UV.x>9.5) {
			// Two tensioned sails. Luminous hem, compass stitch and vertical linen.
			vec2 local=UV-vec2(10.,0.);
			float aa=clamp(max(length(dx),length(dy)),.0008,.043);
			float rib=abs(fract(local.x*10.+.5)-.5);
			float hem=1.-smoothstep(.016,.016+aa*10.,rib);
			vec2 sun=(local-vec2(.48,.509))*vec2(1.,4.1);
			float rad=length(sun);
			float ring=1.-smoothstep(.018,.018+aa*2.1,abs(rad-.284));
			vec2 face=abs(sun);
			float star=min(face.x+face.y*3.73,face.y+face.x*3.73);
			float logo=max(ring,1.-smoothstep(.245,.245+aa*1.7,star));
			hb_dress(material,c,47,1.93,.035,.81);
			c*=1.-hem*.14;
			c=mix(c,(c.r>c.b*.7 ? vec3(.862,.386,.219) : vec3(.974,.893,.631)),logo);
			lamp=.027+(.31+.218*logo+.122*local.y)*night;
			r=.632;
		} else if (UV.x>7.5) {
			// Coach lights through tinted glazing, hand straps and dark rubber seals.
			vec2 uv=UV-vec2(8.,0.);
			float k=clamp(length(dx)+length(dy),.001,.065);
			vec2 pane=abs(uv-.5);
			float frame=1.-smoothstep(.447,.456+k,max(pane.x,pane.y));
			vec3 ray=reflect(-normalize(mat3(INV_VIEW_MATRIX)*VIEW),normalize(wn));
			float glint=1.-smoothstep(.012,.132,abs(ray.y+.084+ray.x*.069));
			vec2 ride=uv+ray.xy*vec2(.112,-.119);
			vec2 q=vec2(abs(ride.x-.5)-.27,ride.y-.418);
			float loop=1.-smoothstep(.009,.015+k,abs(length(q)-.067));
			float handle=max(loop,(1.-smoothstep(.009,.014+k,abs(q.x)))*step(q.y,-.066));
			float topbar=1.-smoothstep(.014,.024+k,abs(ride.y-.159));
			float shade=smoothstep(.551,.81,ride.y);
			vec3 cabin=mix(vec3(.30,.44,.58),vec3(.46,.68,.84),1.-uv.y);
			cabin=mix(cabin,vec3(.953,.739,.44)-vec3(.329,.37,.26)*shade,.86*night);
			cabin=mix(cabin,vec3(.074,.136,.192),shade*.739);
			cabin=mix(cabin,vec3(.223,.192,.186),max(handle,topbar)*.739);
			cabin+=vec3(.194,.157,.122)*(1.-smoothstep(.041,.06,abs(ride.y-.116)));
			c=mix(vec3(.082,.104,.156),cabin+vec3(.1,.137,.158)*glint,frame);
			lamp=(.078+.792*night)*frame;
			r=.21;
		} else if (UV.x>5.5) {
			vec2 p=UV-vec2(6.5,.5);
			float rad=length(p);
			float aa=clamp(max(length(dx),length(dy)),.0006,.074);
			float spoke=atan(p.y,p.x+.0001)*7.6394;
			float wire=smoothstep(.174,.296,abs(fract(spoke)-.5))*smoothstep(.089,.151,rad);
			float rim=1.-smoothstep(.009,.02,abs(rad-.327));
			float pin=max(1.-smoothstep(.006,.016,abs(rad-.411)),rim);
			c=mix(c*.36,c*.72,1.-smoothstep(.44-aa,.44+aa,max(abs(p.x),abs(p.y))));
			c*=.671+.282*smoothstep(.426,.447,max(abs(p.x),abs(p.y)));
			c=mix(c,mix(vec3(.127,.146,.131),vec3(.407,.431,.471),max(pin,wire)),1.-smoothstep(.41-aa,.41+aa,rad));
			r=.697;
		} else if (UV.x>3.5) {
			vec2 p=UV-vec2(4.5,.5);
			float wave=sin(24.7*p.x-1.813*TIME+sin(p.y*37.))+cos(34.*p.y+1.584*TIME+sin(11.3*p.x));
			float ring=length(p);
			float ripples=cos(ring*117.-TIME*2.756+.781*wave);
			float glint=smoothstep(.89,.999,ripples)*(.31+.342*sin(p.x*19.+p.y*33.));
			c=mix(vec3(.049,.312,.398),vec3(.077,.818,.802),clamp(.6+wave*.157+.142*ripples,0.,1.));
			c=mix(c,vec3(.872,.964,1.),smoothstep(.471,.505,ring)+.352*glint);
			lamp=.19+glint*.78;
			r=.176;
		} else {
			float page=step(1.5,UV.x);
			vec2 local=UV-vec2(page*2.,0.);
			c*=textureGrad(tickets,vec3(local,page),dx,dy).rgb;
			lamp=mix(.735,.527,page);
			r=.488;
		}
#endif
	} else if(tag>67.5){
		hb_stage(c,lamp,r,tag,UV,dx,dy,TIME);
	} else if(tag>62.5){
		if(tag>66.5){
			float rib=abs(fract(UV.y*7.)-.5);
			float strength=1.-smoothstep(.022,.11,length(dx)+length(dy));
			c*=1.-.279*strength*smoothstep(.416,.499,rib);
			lamp=.932;
			r=.714;
		} else if(tag>65.5){
			// Seigaiha scallops on the hand-dyed valance, with a thicker hem.
			vec2 g=vec2(UV.x*9.,UV.y*4.);
			g.x+=.5*floor(g.y);
			vec2 st=fract(g);
			float a=length(vec2(st.x-.5,(st.y-1.)*.528));
			float b=abs(fract(a*7.62)-.5);
			float fade=1.-smoothstep(.005,.037,length(dx)+length(dy));
			float trim=abs(abs(UV.y-.5)-.421);
			float edge=1.-smoothstep(.021,.034,trim);
			float seam=smoothstep(.388,.487,b)*(1.-smoothstep(.446,.493,a));
			float pattern=max(edge*.899,seam*fade*.585);
			c=mix(c,vec3(.993,.829,.576),pattern);
			c*=.883+.104*cos(UV.x*TAU*11.7);
			hb_dress(material,c,47,.692,.044,.603);
		} else if(tag<64.5){
			c*=textureGrad(festival,UV,dx,dy).rgb;
			lamp=tag>63.5?.82:0.;
			r=.65;
		} else {
			hb_dress(material,c,15,1.95,.495,.92);
			r=.81;
		}
	} else if(tag>59.5){
		if(tag>61.5) {
			vec2 tc=vec2(2.,258.)/1024.+UV*(252./1024.);
			c*=textureGrad(park_signs,tc,dx*.2461,dy*.2461).rgb;
			vec2 hand=UV-.5;
			float dh=length(hand-hands.xy*clamp(dot(hand,hands.xy),-.057,.248));
			float dm=length(hand-hands.zw*clamp(dot(hand,hands.zw),-.072,.369));
			float aa=clamp(length(dx)+length(dy),.003,.042)*.65;
			c=mix(c,vec3(1.,.89,.61),1.-smoothstep(-aa,aa,min(dh-.019,dm-.013)));
			lamp=.71;
		} else {
			c*=textureGrad(park_signs,UV,dx,dy).rgb;
			lamp=tag>60.5?.53:0.;
		}
	} else if(tag>39.5){
		c*=textureGrad(folio,vec3(s,tag-24.),dx,dy).rgb;
		lamp=.97;
	} else if(tag>15.5){
		vec4 tile=textureGrad(folio,vec3(s,tag-16.),dx,dy);
		c*=tile.rgb;
		float glass=tile.a;
		int type=int(tag+.5)-16;
		int key=type==6||type==13 ? 5 : (type==8 ? 14 : (type==4?52:(type==3 || type==5 ? 7 : 12)));
		hb_dress(material,c,key,hb_course(key),.37,(1.-glass)*(type==14 ? .0:.92));
		float fres=pow(1.-clamp(dot(NORMAL,VIEW),.0,1.),2.);
		vec3 eye=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
		vec3 ray=reflect(-eye,normalize(wn));
		vec3 sky=hb_mirror(wp,ray,haze,fres,night,length(CAMERA_POSITION_WORLD-wp));
		float tone=hb_dwell(floor(UV),vec2(floor(dot(wn.xz,wp.xz)+.365),tag));
		hb_room(c,emission,type,s,dx,dy,-eye,normalize(wn),tone,glass,night,length(VERTEX),false);
		c=mix(c,sky,glass*clamp(.358+fres*.38-night*.28,.0,1.));
		r=mix(.89,.31,glass);
	} else if(abs(tag-6.)<.5) {
		lamp=1.05;
	} else {
		bool wood=c.r>c.b*1.30 && c.r>c.g*1.12 && tag<5.5;
		int slot=tag>6.5 ? hb_enamel(c) : (wood ? 45 : (wn.y>.68 ? 61 : 4));
		if(abs(tag-7.)<.5){slot=48;}
		if(abs(tag-12.)<.5){slot=40;}
		hb_dress(material,c,slot,tag>6.5 ? 1.72 : 3.26,wood?.24:.065,.84);
		r=tag>6.5 ? min(.44,material.grit):material.grit;
	}
	float ao = wp.x>1340. ? .45*(1.-smoothstep(6.17,7.34,wp.y)) : hb_at(wp.xz+wn.xz*1.85).g;
	c*=vec3(1.)-vec3(.14,.12,.09)*ao;
	c*=1.-rain*.097;
	if(lamp>.01){
		emission=c*(.285+.82*night)*lamp;
	}
	ALBEDO=screen_value(clamp(c,vec3(.002),vec3(1.)));
	EMISSION=screen_value(max(emission,vec3(0.)));
	NORMAL=hb_polish(NORMAL,material);
	METALLIC=material.alloy*.44;
	ROUGHNESS=max(.145,r*(1.-rain*.28*step(wn.y,.5)));      // SCN-13：朝上的面雨天不反光
	HB_CAP
}
