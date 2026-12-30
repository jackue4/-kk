// Drawn by the existing exterior material. The offline survey supplies ambient
// shadow/spill fields and the stonework of the three public squares.
#include "res://shaders/city/hb_center.gdshaderinc"
uniform sampler2D hb_wards : filter_linear, repeat_disable;
uniform sampler2D hb_inlay : filter_linear_mipmap_anisotropic, repeat_disable;
#ifdef HB_LITE
uniform sampler2D hb_grain : filter_linear_mipmap, repeat_enable;
#else
uniform sampler2D hb_grain : filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform sampler2DArray hb_parlor : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray hb_channel : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D hb_goods : filter_linear_mipmap_anisotropic, repeat_disable;
varying flat float ward_display;
uniform float ward_night = 0.;
varying vec3 ward_p;
varying vec3 ward_n;

// In pond-space each annulus advances with its own current. Each fragment
// evaluates one carp at most, including its pectoral fins and a submerged shadow.
vec3 ward_carp(vec3 water,vec2 q,float t,vec2 ripple,float aa) {
	vec2 z=q*vec2(1.,.77778)+ripple*.138;
	float r=length(z);
	if(r<3. || r>18.91 || aa>.111){return water;}
	float line=floor((r-3.)/3.2);
	float center=4.6+line*3.2;
	float count=3.+line;
	float dir=mod(line,2.)==1.?-1.:1.;
	float travel=t*(.001745329*(65.-line*10.));
	float sector=((atan(z.y,z.x)*dir-travel+line*1.853)/TAU+.5)*count;
	float seed=mod(floor(sector),count)+line*7.;
	float dye=fract(seed*.7496+.231);
	float wave=seed*4.836+t*1.48178;
	float x=(fract(sector)-.34-.287*dye)*TAU*center/count+.232*sin(wave*.23);
	float y=r-center-.78*sin(travel*5.+seed);
	if(abs(x)>1.72 || abs(y)>.57){return water;}
	vec2 p=vec2(x,y)/(.87+dye*.36);
	float wiggle=sin(wave*3.-p.x*6.24);
	p.y+=wiggle*(.024+.104*clamp(-p.x*1.85,0.,1.));
	float ao=length((p+vec2(.083,.13))*vec2(.4,1.));
	water*=1.-.32*(1.-smoothstep(.059,.294,ao));
	float fin=length(vec2((p.x-.053)*1.4,abs(p.y)-.136)+vec2(abs(p.y)*.94,0.))-.094;
	float fork=abs(p.y)-(.052-.361*(p.x+.339));
	float tail=max(fork,max(p.x+.29,-p.x-.582-abs(p.y)*.96));
	float body=length(p*vec2(.313,1.))-.117-.073*p.x;
	float edge=min(body,min(fin,tail));
	float cover=1.-smoothstep(-aa,aa,edge);
	vec3 gold=mix(vec3(1.,.283,.073),vec3(1.,.684,.094),step(.617,dye));
	vec3 pearl=vec3(1.,.96,.877);
	float spot=min(length(p-vec2(.169,.017)),length(p+vec2(.102,-.067))*.72);
	spot=min(spot,length(p+vec2(.272,.048))*1.43);
	vec3 scales=mix(gold,pearl,smoothstep(.081-aa,.115+aa,spot)*step(.14,dye));
	scales=mix(scales,vec3(.107,.151,.19),step(.76,dye)*(1.-smoothstep(.044,.064+aa,length(p-vec2(-.024,-.058)))));
	scales=mix(scales,pearl,(1.-smoothstep(-.082,.012,abs(p.y)-.059))*.27);
	float eye=length(vec2(p.x-.274,abs(p.y)-.067));
	scales*=.28+.72*smoothstep(.009,.024+aa,eye);
	scales=mix(scales,pearl,.61*smoothstep(-.002,.018+aa,body));
	float wake=abs(abs(p.y)-(.022-.162*p.x));
	water+=vec3(.135,.172,.147)*(1.-smoothstep(.004,.015+aa,wake))*(1.-smoothstep(.4,1.33,-p.x))*smoothstep(.0,.33,-p.x);
	return mix(water,scales*vec3(1.13,1.045,1.),cover*(1.-smoothstep(.035,.111,aa))*.948);
}

vec3 ward_pool(vec2 p,vec3 eye,vec2 dx,vec2 dy,float hour) {
	vec2 q=p+vec2(800.,722.);
	float edge=length(q/vec2(21.,27.));
	vec2 current=vec2(.016,.008)*hour;
	vec2 to_uv=vec2(.081,.157);
	vec2 waves=textureGrad(hb_grain,p*to_uv+current,dx*to_uv,dy*to_uv).gb;
	float w=textureGrad(hb_grain,p*to_uv*.47-current.yx,dx*.048,dy*.048).g;
	vec2 ripple=waves-.5;
	float deep=smoothstep(.12,.97,edge+ripple.x*.21);
	vec3 clear=mix(vec3(.092,.35,.43),vec3(.248,.686,.646),deep);
	float shadow=1.-smoothstep(2.18,4.7,abs(q.y));
	vec3 ref=reflect(-eye,normalize(vec3(ripple.x*.17,1.,ripple.y*.19)));
	vec3 sky=mix(vec3(.794,.871,.922),vec3(.235,.551,.786),clamp(ref.y,0.,1.));
	float girder=abs(q.y+ref.z*(2.-abs(q.x)*.038)/max(.18,ref.y)+ripple.x);
	sky=mix(sky,vec3(.175,.225,.235),1.-smoothstep(2.2,2.72,girder));
	sky=mix(sky,vec3(.654,.263,.189),.86*(1.-smoothstep(.09,.201,abs(girder-2.75))));
	float fres=pow(clamp(1.-eye.y,0.,1.),2.);
	clear=ward_carp(clear,q,hour,ripple,max(.004,.47*(length(dx)+length(dy))));
	clear=mix(clear,sky,.183+.556*fres);
	float caustic=1.-smoothstep(.014,.032,abs(w-waves.x+.05));
	float rim=1.-smoothstep(.017,.042,abs(edge-.921+.081*ripple.x));
	clear=clear*(.946+.267*(waves.g-.5))+.11*caustic+.24*rim;
	clear=mix(clear,vec3(.94,.985,.984),smoothstep(.842,.907,waves.y)*.75);
	return clear*(1.-shadow*.411);
}


void ward_surface(inout vec3 color,inout float strength,inout vec3 bounce,
					vec3 eye,vec3 normal,vec2 uv,float id,vec2 dx,vec2 dy,vec3 px,vec3 py,float time,float dist) {
	vec3 p=ward_p;
#ifdef CE_WARD
	// 手机：一份只管一个街区（0 参道、1 竹下通、2 道玄坂），别的街区的段落编译时就去掉
	bool shrine=CE_WARD==0;
	bool sweets=CE_WARD==1;
	bool music=CE_WARD==2;
#else
	bool shrine=p.x<0. && p.z<0.;
	bool sweets=p.x>0.;
	bool music=p.z>0.;
#endif
	vec2 center=shrine ? vec2(-720.) : (sweets ? vec2(720.,-600.) : vec2(-720.,600.));
	vec2 delta=p.xz-center;
	if(max(abs(delta.x),abs(delta.y))>125.){return;}
	vec2 root=shrine?vec2(.25): (sweets?vec2(.75,.25):vec2(.25,.75));
	vec2 map_uv=delta/512.+root;
	vec4 field=textureLod(hb_wards,map_uv,0.);
	float height=p.y-field.g*64.;
	float floor_ao=field.r*(1.-smoothstep(.1,6.,height));
	float foot=1.-smoothstep(.1,.58,height);

	vec3 n=normalize(normal);
	vec3 albedo=color;
	vec2 planar=(abs(n.y)>.64?p.xz:(abs(n.z)>.55?p.xy:p.zy))*.405;
	vec2 gx=(abs(n.y)>.64?px.xz:(abs(n.z)>.55?px.xy:px.zy))*.405;
	vec2 gy=(abs(n.y)>.64?py.xz:(abs(n.z)>.55?py.xy:py.zy))*.405;
#ifdef HB_FLOW
	float mottling=texture(hb_grain,planar*.126).g;
#else
	float mottling=textureGrad(hb_grain,planar*.126,gx*.126,gy*.126).g;
#endif
	float weather=1.+.06*(mottling-.55);      // SCN-12：只留二十米一片的深浅，不要颗粒
	float d_ao=0.;
	float night_dim=0.;
	

	if(shrine && id<-.5 && n.y>.98 && abs(p.y-9.79)<.052 && length((p.xz-vec2(-800.,-722.))/vec2(21.,27.))<1.) {
		albedo=ward_pool(p.xz,eye,px.xz,py.xz,time);
		bounce=vec3(.175,.375,.524)*(.065+.23*ward_night)*albedo;
	} else if(n.y>.58 && height<.36 && id>-.5 && id<11.5) {
		night_dim=(abs(id-2.)<.4 ? .357 : .21)*smoothstep(.45,1.,ward_night);      // 夜里地面压暗，和 city_ground 的 pave_dim 一样：铺装 .21，沥青再乘 1.7
		if(abs(id-9.)<.4){
			vec3 grass=mix(vec3(.50,.665,.325),vec3(.555,.71,.35),smoothstep(.30,.80,mottling));
			albedo=mix(albedo,grass,.75);
		} else if(abs(id-2.)<.4){
			albedo=mix(albedo,vec3(.459,.467,.49),.85)*weather;
			if(music && p.x>-744.){
				float wide=max(abs(px.z)+abs(py.z),.003);
				float border=clamp(min((.06-abs(abs(delta.y)-5.419))/wide+.5,.12/wide),0.,1.);
				float gap=min(abs(p.x+668.),abs(p.x+740.));
				border*=smoothstep(4.,4.27,gap);
				albedo=mix(albedo,vec3(.885,.89,.885),border);
			}
		} else if(abs(id-8.)<.45) {
			vec2 q=p.xz-vec2(-720.,-724.);
			float rake=sin(length(q)*31.);
			float crisp=1.-smoothstep(.02,.07,max(length(px),length(py)));
			albedo*=vec3(.92,.91,.88)*(1.+rake*.05*crisp);
		} else {
			// World-space grout stays continuous through the road/terrace grade.
			vec3 tile=textureGrad(hb_inlay,map_uv,px.xz/512.,py.xz/512.).rgb;
			if(music){tile=min(tile*vec3(1.17,1.12,1.),vec3(.88));}      // SCN-12：道玄坂的广场原来偏蓝紫，拉回浅石色
			vec2 seam=abs(fract(p.xz*vec2(.691,1.375))-.5);
			float width=clamp(.53*(length(px)+length(py)),.002,.219);
			float joint=smoothstep(.486-width,.491+width,max(seam.x,seam.y));
			float sharp=1.-smoothstep(.02,.07,width);
			if (abs(id-1.)<.5) {joint*=.114;}
			albedo=mix(tile*(.84+albedo*.30),albedo,.273);
			albedo*=weather*(1.-.10*joint*sharp);
		}
	} else if(abs(id-14.)<.45 || abs(id-17.)<.45 || abs(id-12.)<.45 || abs(id-13.)<.45) {
		float shop=step(13.5,id);
		vec3 ray=reflect(-eye,n);
		float fres=pow(1.-clamp(dot(n,eye),.0,1.),2.);
		vec3 glass=hb_mirror(p,ray,vec3(.32,.42,.53),fres,ward_night,dist);
		vec2 slat=fract(uv);
		vec2 offset=vec2(dot(-eye,vec3(n.z,0.,-n.x)),eye.y)/max(.45,dot(eye,n));
		if(shop>.5){
			if(ward_display>=19.5) {
				vec2 sheet=(vec2(12.+256.*(ward_display-20.),21.)+slat*vec2(231.,211.))/1024.;
				vec2 step_uv=vec2(231.,211.)/1024.;
				albedo=textureGrad(hb_goods,sheet,dx*step_uv,dy*step_uv).rgb;
				strength=.249+.63*ward_night;
			} else {
				float k=max(0.,ward_display-1.);
				if(music && id>16.5 && ward_display<.5) {
					// One album per three lobby windows. Keep the existing door frames.
					vec2 disc=p.xz-vec2(-806.,600.);
					if(dot(disc,disc)<113.){
						float arc=-atan(disc.y,disc.x)*(4./TAU)+.5;
						slat=vec2(fract(arc),uv.y);
						dx.x*=.25;
						dy.x*=.25;
						k=mod(floor(arc),2.)==1.?6.:8.;
					} else {
						k=floor(uv.x)==1. ? 5.:8.;
					}
				}
				vec4 face=textureGrad(hb_parlor,vec3(slat,k),dx,dy);
				float pane=smoothstep(.46,.83,face.a);
				if(pane>.03 && dist<34.) {
					vec2 st=clamp(slat+offset*vec2(.014,.023),vec2(.015),vec2(.985));
					vec4 back=textureGrad(hb_parlor,vec3(st,k),dx,dy);
					face.rgb=mix(face.rgb,back.rgb,pane*smoothstep(.54,.9,back.a)*(1.-smoothstep(20.,34.,dist)));
				}
				albedo=mix(face.rgb,glass,pane*(.164+.228*fres)*(1.-.6*ward_night));
				strength=(.117+.715*ward_night)*(.26+.74*face.a);
			}
		} else {
			float rim=smoothstep(.435,.486,max(abs(slat.x-.5),abs(slat.y-.5)));
			float key=ward_display+(id>12.5 ? 16.:0.);
			vec2 place=vec2(mod(key,4.),mod(floor(key*.25),2.));
			vec2 st=clamp(slat+offset*vec2(.085,.118),vec2(.025),vec2(.975));
			vec2 scale=vec2(.25,.5);
			vec4 room=textureGrad(hb_parlor,vec3((place+st)*scale,12.+floor(key/8.)),dx*scale,dy*scale);
			float indoor=1.-smoothstep(48.,138.,dist);
			albedo=mix(albedo,room.rgb,indoor*(1.-rim)*.85);
			strength*=.215+.785*ward_night;
			albedo=mix(albedo,glass,(.411+.267*fres)*(1.-rim)*(1.-.711*strength));
		}
	} else if(abs(id-15.)<.45) {
		float band=abs(fract(p.y*11.3)-.5);
		float clarity=1.-smoothstep(.012,.045,max(length(px),length(py)));
		float ridge=smoothstep(.304,.416,band)*clarity;
		float frame=smoothstep(.438,.492,abs(fract(uv.x)-.5));
		albedo=mix(color,vec3(.554,.541,.541),.648)*(1.04-.18*ridge-.14*frame);
		albedo*=weather*(.88+.12*smoothstep(.174,1.,height));
	} else if(id>99. && ward_display>=63.5) {
		float cap=ward_display-64.;
		vec2 sheet=vec2(mod(cap,2.),floor(mod(cap,16.)*.5));
		vec2 bounds=clamp(uv,vec2(.006,.039),vec2(.994,.961));
		vec2 cell=vec2(.5,.125);
		albedo=textureGrad(hb_parlor,vec3((sheet+bounds)*cell,16.+floor(cap/16.)),dx*cell,dy*cell).rgb;
		strength=clamp(.18+strength*.75+ward_night*.24,0.,1.);
	} else if(id>99.0){
		vec2 disc=p.xz-vec2(-806.,600.);
		if(music && dot(disc,disc)<119. && p.y>39.8 && p.y<66.11) {
			// The three posters face the uphill street and both side squares. Use
			// the arc length for filtering even across the atan discontinuity.
			float x=-atan(disc.y,disc.x)*(3./TAU)+.5;
			float col=mod(floor(x),3.);
			float row=step(52.9,p.y);
			float v=(p.y-39.9525-13.4*row)/12.6;
			vec2 st=vec2(fract(x),1.-v);
			float f=fract(time*(1./9.));
			float which=mod(floor(time*(1./9.)),3.);
			float wipe=step(st.x+.37*st.y,clamp((f-.87)*10.55,0.,1.38));
			float ad=row>.5?mod(col+1.,3.):mod(col+which+wipe,3.);
			float card=row>.5 ? (ad<.5 ? 1.: (ad<1.5 ? 16.:7.)) : 9.*ad;
			vec2 wall=-disc.yx*vec2(-1.,1.)*(3./(TAU*106.));
			vec2 gx=vec2(dot(px.xz,wall),-px.y/12.6);
			vec2 gy=vec2(dot(py.xz,wall),-py.y/12.6);
			vec3 picture=textureGrad(hb_channel,vec3(st,card),gx,gy).rgb;
			float seam=smoothstep(.483,.497,abs(st.x-.5));
			float pixel=fract(st.y*239.);
			float sharp=1.-smoothstep(.001,.006,length(gx)+length(gy));
			albedo=mix(picture*(.996-.162*sharp*step(.832,pixel)),vec3(.16,.13,.24),seam);
			strength=(.629+.374*ward_night)*(1.-seam);
		} else {
			strength=clamp(.17+strength*.72+ward_night*.22,0.,1.);
		}
	} else {
		albedo*=weather;
		if(shrine && id<-.5 && color.r>color.g*1.7) {
			albedo*=vec3(.92,.86,.82);      // 朱漆压一点亮度，留住红
		}
		if(abs(id-7.)<.45){
			float rib=abs(fract(uv.x*8.)-.5);
			albedo*=vec3(.80,.87,.95)*(.88+.16*smoothstep(.039,.44,rib));
		}
		if(n.y<-.5){albedo*=.86;}
		if(id>2.5 && id<11.8 && height>1.5 && n.y>.874){hb_roof(albedo,p);}
		if(id>2.5 && id<12. && abs(n.y)<.35) {
			vec4 upper=hb_at(p.xz+1.13*n.xz);
			d_ao=.447*upper.g*(1.-smoothstep(1.,22.,height));
		}
		if(id<0. && strength<.01 && height>.6) {
			albedo=min(albedo,vec3(.88));      // 白墙留一点余量，太阳下不死白
		}
	}
	// 接触变暗：偏蓝、只留一半。墙脚那一条只算在墙上，地面本身不再整片压暗
	color=albedo*(1.-vec3(.24,.20,.13)*min(1.,floor_ao+d_ao+.25*foot*(1.-abs(n.y))));
	vec3 lamp=field.b*vec3(.99,.423,.144)+field.a*vec3(.185,.475,.972);
	if(music){lamp*=vec3(1.,.88,1.4);}
	bounce+=color*lamp*(1.-smoothstep(.13,6.,height))*(.012+.36*ward_night);      // 底色调亮以后灯光份额压回来
	color*=1.-night_dim;
}
