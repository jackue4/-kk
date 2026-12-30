// 潮騒线两站及沿线地标。上半幅站牌跟随两条实际运行曲线，下半幅钟面随全城时间。
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define CEL_BAND
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
uniform sampler2D route_art : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 hands=vec4(0.,-1.,0.,-1.);
uniform vec4 departures=vec4(0.);
uniform float night=0.;
uniform float rain=0.;
uniform vec3 haze=vec3(.665,.84,.985);

varying vec3 local_pt;
varying vec3 scene;
varying vec3 tint;
varying flat float line;
varying flat float style;

void vertex() {
	highp float css=UV2.y;
	highp float r=floor(css/65536.);
	highp float g=floor((css-65536.*r)/256.);
	tint=vec3(r,g,css-65536.*r-256.*g)/255.;
	local_pt=VERTEX;
	scene=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	line=step(1400.,MODEL_MATRIX[3].x);
	style=UV2.x;
}
vec3 display(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c,vec3(.0)),vec3(2.2));
#endif
}
float bar(vec2 st,vec2 r,float aa) {
	vec2 d=abs(st)-r;
	float edge=length(max(d,vec2(0.)))+min(max(d.x,d.y),0.);
	return 1.-smoothstep(.027-aa,.045+aa,edge);
}
float seg(vec2 st,int numeral,float aa) {
	const int pattern[10]=int[10](63,6,91,79,102,109,125,7,127,111);
	int code=pattern[clamp(numeral,0,9)];
	vec2 p=st-vec2(.5,.5);
	p.y*=1.407;
	float light=0.;
	vec2 wide=vec2(.192,.018);
	vec2 high=vec2(.020,.166);
	if((code&1)!=0){ light+=bar(p+vec2(0.,.488),wide,aa); }
	if((code&2)!=0){ light+=bar(p-vec2(.273,-.244),high,aa); }
	if((code&4)!=0){ light+=bar(p-vec2(.273,.244),high,aa); }
	if((code&8)!=0){ light+=bar(p-vec2(0.,.488),wide,aa); }
	if((code&16)!=0){ light+=bar(p+vec2(.273,-.244),high,aa); }
	if((code&32)!=0){ light+=bar(p+vec2(.273,.244),high,aa); }
	if((code&64)!=0){ light+=bar(p,wide,aa); }
	return min(1.,light);
}
void fragment() {
	float dist=length(VERTEX);
	HbFace material=hb_face(scene,NORMAL,mat3(INV_VIEW_MATRIX),dist);
	int id=int(style+.5);
	vec3 c=tint;
	vec3 emit=vec3(.0);
	vec3 p=local_pt;
	float x=p.x;
	float z=abs(p.z);
	float aa=max(.001,.52*length(fwidth(vec2(x,z))));
	float rib=abs(mod(x+3.5,7.)-3.5);
	float lamp=1.-smoothstep(2.18,2.92,abs(mod(x,5.7)-2.85));
	float halo=exp(-.946*abs(z-5.25))*(.49+.51*lamp);
	float alloy=.0;
	vec2 du=dFdx(UV);
	vec2 dv=dFdy(UV);
	if (id>=30) {
		if (id==33 || id==34 || id==37) {
			c*=textureGrad(route_art,UV,du,dv).rgb;
			if (id==33) {
				// Glass skin. Reflections strengthen below grazing incidence.
				vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
				float grazing=1.-max(.01,dot(NORMAL,VIEW));
				float stripe=abs(fract(.312+scene.y*.071+dot(ray.xz,vec2(.59,.22)))-.5);
				float spec=1.-smoothstep(.012,.112,stripe);
				float clear=smoothstep(-.19,.39,ray.y);
				vec3 reflection=mix(vec3(.42,.60,.76)*(1.-.6*night),haze,clear*.91+spec*.09);
				float sheen=.132+.287*grazing*grazing+.143*spec+.188*clear;
				c=mix(c*vec3(1.06,1.,1.02),reflection,sheen);
				emit=c*(.28+.59*night)+spec*clear*vec3(.036,.042,.045);
				alloy=.093;
				material.grit=.211+.113*rain;
			} else if(id==37) {
				// The old casing is shared with the surrounding arch. The raised
				// clock face follows the same hour as the station clock.
				vec2 hand=(UV-vec2(.875,.625))*(1024./251.75);
				float span=max(.0005,(length(du)+length(dv))*1.53);
				float dh=length(hand-hands.xy*clamp(dot(hand,hands.xy),-.064,.245));
				float dm=length(hand-hands.zw*clamp(dot(hand,hands.zw),-.085,.345));
				float d0=length(hand);
				float solid=1.-smoothstep(.0,span+.004,min(dh-.018,dm-.011));
				c=mix(c,vec3(.043,.164,.205),solid);
				c=mix(c,vec3(.91,.408,.12),1.-smoothstep(.022,.039+span,d0));
				emit=c*(.44+.55*night);
				material.grit=.29;
			} else {
				emit=c*(.25+.58*night);
				material.grit=.518;
			}
		} else if(id==35){
			emit=c*(.71+1.037*night);
			material.grit=.31;
		} else if(id==36){
			// Petals, foliage and cloth take a small amount of sky light.
			float top=.5+.5*(mat3(INV_VIEW_MATRIX)*NORMAL).y;
			hb_dress(material,c,56,.953,.102,.482);
			c*=.837+top*.218;
			emit=c*(.153+top*.138);
			material.grit=.821;
		} else if(id==38){
			float len=length(p.xz);
			vec2 q=p.xz/len;
			float ray=cos(dot(q,vec2(7.,13.))*.85+TIME*.792);
			float crest=sin(len*12.-TIME*2.646+.98*ray+.423*sin(p.x*6.31+TIME));
			float ripples=.5+.5*sin(17.78*len+TIME*1.816+ray*2.74);
			float flash=smoothstep(.631,.978,crest)*ripples;
			c=mix(vec3(.051,.359,.514),vec3(.17,.807,.79),.5+.21*ray+.27*crest);
			c=mix(c,haze,.294+.28*(1.-clamp(dot(NORMAL,VIEW),.0,1.)));
			c+=flash*.288;
			emit=c*vec3(.233,.481,.487)*(.72+night)+flash*.234;
			material.grit=.124;
		} else if(id==39){
			float bead=sin(UV.x*62.832-TIME*16.17);
			float film=1.-abs(2.*UV.y-1.);
			c=mix(c,vec3(.97,1.,1.),.482*film+.49*smoothstep(.43,.976,bead));
			emit=c*(.526+.342*night+.121*bead);
			material.grit=.151;
		} else {
			int slot=id==31 ? 52 : id==32 ? 33 : 54;
			hb_dress(material,c,slot,id==32 ? 1.52 : 1.86,id==30 ? .152 : .253,.808);
			alloy=id==30 ? .241 : .0;
			emit=c*.147;
		}
	} else if (id>=10 && id<=13) {
		float row=id==10 ? .0 : id==11 ? 208. : id==12 ? 352. : 456.;
		float height=id==10 ? 208. : id==11 ? 144. : id==12 ? 104. : 56.;
		float half_sheet=id==10 ? step(0.,x) : line;
		vec2 point=vec2(half_sheet*512.+2.33,row+2.311)+clamp(UV,vec2(0.),vec2(1.))*vec2(507.34,height-4.622);
		c=texture(route_art,point/1024.).rgb;
		float edge=min(min(UV.x,1.-UV.x)*5.,min(UV.y,1.-UV.y));
		c*=.816+.184*smoothstep(.0,.032,edge);
		if(id==12) {
			vec2 panel=(UV-vec2(.625,.116))*vec2(11.728,1.327);
			float blur=clamp(.32*length(fwidth(panel)),.001,.142);
			float t=line<.5 ? (p.z<.0 ? departures.x:departures.y) : (p.z<.0 ? departures.z:departures.w);
			if(panel.x>=.0 && panel.x<3. && panel.y>=.0 && panel.y<1.) {
				float power=panel.x<1. ? 100. : panel.x<2. ? 10. : 1.;
				float value=floor(t/power);
				float led=seg(vec2(fract(panel.x),panel.y),int(mod(value,10.)),blur);
				if(power>99. && value<1.) { led=0.; }
				c=mix(c,t<8. ? vec3(.21,1.,.638) : vec3(.99,.699,.138),led);
			}
			emit=1.164*c;
		} else {
			emit=c*(.484+.382*night+.089*lamp);
		}
		material.grit=.32;
	} else if(id==3) {
		// 木肋、隔音板及两排灯槽。按世界米衰减灯槽内外的暖色。
		float joint=abs(fract(x*.849+.5)-.5)/.849;
		float batten=abs(fract((z-5.25)*6.+.5)-.5)/6.;
		float band=1.-smoothstep(.331,.332+aa,abs(z-5.25));
		float bead=1.-smoothstep(.012,.024+aa,batten);
		hb_dress(material,c,19,2.47,.211,.805);
		vec3 timber=vec3(.72,.516,.329);
		hb_dress(material,timber,32,3.86,.272,.705);
		c=mix(c,timber,smoothstep(3.14,3.52,z)*(1.-band));
		c*=1.-.42*bead*(1.-smoothstep(.036,.096,aa));
		c*=1.-.366*(1.-smoothstep(.006,.02+aa,joint));
		c*=.736+.264*smoothstep(.056,.633,rib);
		emit=c*vec3(1.,.919,.791)*(.225+.081*night+halo*.49);
		emit+=vec3(.36,.344,.293)*band*lamp;
	} else if(id==4 || id==20 || id==22) {
		emit=c*(id==4 ? 1.39 : .816+.341*night);
	} else if(id==2 || id==24) {
		hb_dress(material,c,32,2.46,.263,.93);
		float at=id==24 ? p.y*11. : z*12.;
		c*=1.-.514*(1.-smoothstep(.023,.049+aa*9.,abs(fract(at)-.5)));
		emit=c*vec3(.247,.189,.167);
	} else if(id==21) {
		c=mix(vec3(.051,.552,.525),vec3(.768,.267,.192),line);
		hb_dress(material,c,54,1.75,.123,1.);
		emit=c*.236;
		alloy=.093;
	} else if(id==23) {
		c*=.26+.65*smoothstep(.34,.58,fract(x*24.));
	} else {
		hb_dress(material,c,54,1.65,.126,.829);
		alloy=.364;
		emit=c*(.096+.104*halo);
	}
	ALBEDO=display(c);
	EMISSION=display(emit);
	METALLIC=alloy;
	NORMAL=hb_polish(NORMAL,material);
	ROUGHNESS=material.grit*.842;
	SPECULAR=.154;
	HB_CAP
}
