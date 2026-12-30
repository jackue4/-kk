// All variants share metre-scale materials, shadows and the final lighting.
// hb_city.bin keeps separate land/paint, base/mid/fine, and instanced batches.
#define CEL_BAND
#define HB_REACH
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/city_harbor/cloud_chart.gdshaderinc"
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"

// SCN-05 晴湾。与城区一样手动转换 sRGB，颜色和罩光遮罩共用一份采样。
#include "res://content/map_shibuya/shaders/hb_windows.gdshaderinc"
uniform sampler2DArray bays : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray way : filter_linear_mipmap_anisotropic, repeat_disable;
#define HB_BAY_GLASS
#include "res://shaders/city/hb_echo.gdshaderinc"
uniform sampler2D bounce_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zones : filter_linear_mipmap, repeat_disable;
uniform sampler2D lanes : filter_linear_mipmap, repeat_disable;
uniform sampler2D air : filter_linear_mipmap, repeat_enable;
#include "res://content/map_shibuya/shaders/hb_reach.gdshaderinc"
uniform vec4 solar_beam = vec4(.5,.65,.5,380.);
uniform vec2 signal_state = vec2(0.0,2.0);
uniform float night = 0.0;
uniform float rain = 0.0;
uniform bool distant = false;
uniform float fade_at = 0.0;
uniform vec3 haze = vec3(0.57,0.76,0.94);
varying vec3 world_p;
varying vec3 wn;
varying vec3 dye;
varying flat float tag;

void vertex() {
	tag = UV2.x;
	highp float code = UV2.y;
	highp float red = floor(code * (1.0/65536.0));
	highp float green = floor((code-red*65536.0)*(1.0/256.0));
	dye = vec3(red,green,code-red*65536.0-green*256.0)/255.0;
	if (tag==138. || tag==139.) {
		float aligned=1.-step(.5,abs(dye.r-INSTANCE_CUSTOM.g));
		dye=vec3(INSTANCE_CUSTOM.r*aligned,INSTANCE_CUSTOM.b,0.);
	}
	if (fade_at>0.1) {
		float reduce = 1.0-smoothstep(fade_at*.86,fade_at,distance(CAMERA_POSITION_WORLD,MODEL_MATRIX[3].xyz));
		VERTEX *= reduce;
	}
	world_p = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

float rnd(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float ink(float sd, float r) {
	float w = clamp(fwidth(sd)*.56,.004,.45);
	return (1.0-smoothstep(r-w,r+w,abs(sd))) * min(1.,r*1.8/w);
}
// Coverage in a unit cell averaged across one pixel. Two primitives avoid
// aliasing at a wrap and let the grid fade to the correct mean at low angles.
float stripe_sum(float x,float duty) {
	return floor(x)*duty+min(fract(x),duty);
}
float paint_band(float x,float ratio,float step_w) {
	float w=max(.0002,step_w);
	return clamp((stripe_sum(x+w*.5,ratio)-stripe_sum(x-w*.5,ratio))/w,0.,1.);
}
float joint(float s, float r) {
	return ink(fract(s+.5)-.5,r);
}

// Two courts share an orientation-aware 18.5 x 28.5 m roof frame. A
// continuous distance field keeps the line work legible near the ground.
vec3 court_finish(vec2 uv, vec2 dx, vec2 dy,vec3 panel) {
	vec2 size=vec2(18.5,28.5);
	vec2 q=abs(uv-.5)*size;
	vec2 halfcourt=vec2(7.25,11.4);
	float aa=clamp(length((abs(dx)+abs(dy))*size)*.43,.002,.432);
	float area=max(q.x-halfcourt.x,q.y-halfcourt.y);
	float lane=max(q.x-2.37,5.82-q.y);
	float inside=1.-smoothstep(-aa,aa,area);
	vec3 deck=mix(panel,panel*vec3(.915,1.006,1.),inside);
	deck=mix(deck,vec3(.82,.492,.244)*(.718+.546*panel.g),inside*(1.-smoothstep(-aa,aa,lane)));
	float arc=length(q-vec2(0.,9.813));
	float outside=q.y<9.813 ? abs(arc-6.46) : abs(q.x-6.46);
	float key=abs(length(q-vec2(0.,5.82))-1.64);
	float rim=max(abs(arc-1.22),q.y-9.813);
	float mid=min(q.y,abs(length(q)-1.62));
	float sd=min(abs(area),min(min(mid,key),min(outside,min(abs(lane),rim)))+max(0.,area));
	// Sideline short marks and the three dashes outside each paint box.
	if(q.y>6.8 && q.y<9.93) {
		float notch=max(abs(q.x-2.51)-.14,abs(fract((q.y-.19)/1.)-.5));
		sd=min(sd,notch);
	}
	float stroke=(1.-smoothstep(.036-aa,.036+aa,sd))*min(1.,.069/max(.05,aa));
	return mix(deck,vec3(.97,.974,.889)*(.884+.23*panel.g),stroke);
}

float stroke_dist(vec2 p,vec2 a,vec2 b) {
	vec2 w=b-a;
	vec2 q=p-a;
	return length(q-w*clamp(dot(q,w)/dot(w,w),0.,1.));
}
float road_limit(vec2 u) {
	float bar=stroke_dist(u,vec2(.351,.15),vec2(.351,.916));
	float slope=stroke_dist(u,vec2(.293,.088),vec2(.073,.664));
	float leg=stroke_dist(u,vec2(.073,.664),vec2(.446,.664));
	vec2 e=abs(u-vec2(.737,.5))-vec2(.057,.313);
	float ring=abs(length(max(e,vec2(0.)))+min(max(e.x,e.y),0.)-.104);
	return ink(min(min(bar,slope),min(leg,ring)),.044);
}

// Integrate a painted lane over the pixel footprint. The centre and edges
// widen slightly in an aerial shot, then converge to a sub-pixel average.
float white_paint(float d,float radius,float span) {
	float edge=clamp(span*.50,.003,2.75);
	float area=clamp(radius+edge-abs(d),.0,min(radius,edge)*2.);
	return area*.5/edge;
}
// SCN-12：和城区地面同一做法，每处地面只取一层颜色，砖缝和砂粒都在图集里，不再叠格子、随机色块和噪点。
vec3 land(vec2 p,float dist,HbFace material) {
	vec2 uv = (p-vec2(-64.,1280.))/vec2(1920.,640.);
	vec4 z = texture(zones,uv);
	float curb = (z.r-.5)*32.;
	float pavement = smoothstep(-.18,.12,curb);
	float contact = mix(.82,1.,smoothstep(.0,.31,z.g)) * mix(.96,1.,z.g);
	float edge = ink(curb-.14,.175);
	vec3 soft = texture(grain,p*.044).rgb-.5;
	float slope = smoothstep(.1,.96,z.b+soft.b*.28);
	vec3 grass = mix(vec3(.46,.66,.32),vec3(.60,.77,.37),clamp(.5+soft.g*1.2,0.,1.));
	vec3 tile = vec3(.76,.75,.73);
	vec3 asphalt = vec3(.459,.467,.49);
	if(hb_stock) {
		if(curb>-.20) {
			// 街心铺装沿十字口换色。商业广场保留大块石板。
			int ward=int(mod(floor((p.x+42.)*.00625)+floor((p.y+5.)*.008333)*3.,5.));
			int paving=ward==0 ? 16 : (ward==1 ? 18 : (ward==2 ? 19 : (ward==3 ? 17 : 20)));
			tile=hb_swatch(material,paving,paving==18 ? 3.4 : 3.98).rgb;
			if(slope>.018) {
				grass=mix(grass,hb_swatch(material,24,3.15).rgb,.35);
			}
		}
		if(pavement<.996) {
			asphalt=hb_swatch(material,0,3.44).rgb;
		}
	}
	tile = mix(tile,grass,slope);
	float tact = ink(curb-1.52,.17);
	float pixel = clamp(max(length(dFdx(p)),length(dFdy(p))),.0001,1.);
	if (tact>.002) {
		// 步道变窄或到头时，离路沿的距离在正中间打折，黄条会变宽再收成一个尖。那里距离不再均匀变化，黄条直接断掉。
		const vec2 metre=vec2(1./1920.,1./640.);
		vec2 lean=vec2(textureLod(zones,uv+vec2(metre.x,0.),0.).r-textureLod(zones,uv-vec2(metre.x,0.),0.).r,
			textureLod(zones,uv+vec2(0.,metre.y),0.).r-textureLod(zones,uv-vec2(0.,metre.y),0.).r)*16.;
		tact*=smoothstep(.62,.80,length(lean));
		// A raised stud in the crossing tile, with the chamfer facing the light.
		vec2 pad=fract(p/.069)-.5;
		float disk=1.-smoothstep(.158,.328,length(pad));
		float ridge=disk*(.124+dot(pad,vec2(-.81,-.55)));
		vec2 cut=abs(fract(p/.345)-.5);
		float seam=smoothstep(.461,.496,max(cut.x,cut.y));
		float relief=(ridge*.6-.12*seam)*(1.-smoothstep(.011,.077,pixel));
		tile=mix(tile,vec3(.93,.745,.27)*(.97+relief),tact);
	}
	tile = mix(tile,vec3(.835,.83,.81)*(1.-joint(p.x+p.y,.012)*.18),edge);
	asphalt *= 1.-.22*ink(curb+.15,.137);
	if (curb<.18 && dist<1050.) {
		vec4 m=textureLod(lanes,uv,0.);
		float dx=(m.r*255.+m.g)*.125-16.;
		float width=m.w*25.;
		float mask=smoothstep(.105,.337,m.b)*(1.-smoothstep(638.,1037.,dist));
		float lane=abs(dx)-width*.25;
		float coverage=max(.005,fwidth(dx));
		float edge_aa=max(.005,fwidth(curb));
		float view=smoothstep(92.,432.,dist);
		float yellow=white_paint(abs(dx)-.125,.065+.069*view,coverage);
		float amber=mix(yellow,white_paint(dx,.209+.062*view,coverage),smoothstep(.142,.425,coverage))*step(14.,width);
		float dash=white_paint(lane,.083+.104*view,coverage)*smoothstep(.65,.766,m.b)*step(14.,width);
		float white_line=max(white_paint(curb+.52,.078+.102*view,edge_aa),dash);
		white_line=max(white_line,(1.-step(14.,width))*white_paint(dx,.069+.095*view,coverage)*smoothstep(.54,.625,m.b));
		asphalt=mix(asphalt,vec3(.949,.741,.265),amber*mask);
		asphalt=mix(asphalt,vec3(.885,.89,.885),white_line*mask);
	}
	// Signed alpha above neutral stores mean coverage of paint outside decal range.
	float crossing=max(.0,z.a-.502)*1.21*smoothstep(185.,320.,dist);
	asphalt=mix(asphalt,vec3(.868,.875,.868),crossing);
	float canopy=smoothstep(.01,.47,.502-z.a);
	contact*=1.-.10*canopy;
	vec3 street=mix(asphalt*(1.-.30*night),tile*(1.-.16*night),pavement);
	return street*contact*(1.-night*.04-rain*.16);
}

vec3 deck(vec2 uv,HbFace material) {
	float x=abs(uv.x-.5)*22.;
	vec3 road=hb_stock ? hb_swatch(material,0,3.44).rgb : vec3(.459,.467,.49);
	float mark=max(ink(x-8.25,.086),ink(x-4.2,.085)*step(.41,fract(uv.y/9.)));
	mark=max(mark,ink(x-.26,.11)*.32);
	road=mix(road,vec3(.885,.89,.885),mark);
	road=mix(road,vec3(.974,.707,.229),ink(x-.14,.08));
	road*=1.-.2*joint(uv.y/44.,.002);
	vec3 walk=vec3(.76,.75,.73)*(1.-max(joint(uv.y*1.5,.014),joint(x,.016))*.15);
	return mix(road,walk,smoothstep(8.64,8.70,x))*(1.-night*.34-rain*.14);
}

vec2 city_uv(vec2 p) {
	return (p-vec2(-64.,1280.))/vec2(1920.,640.);
}
float skyline(vec2 p) {
	vec2 uv=city_uv(p);
	float inside=step(0.,min(min(uv.x,uv.y),min(1.-uv.x,1.-uv.y)));
	return textureLod(bounce_map,uv,0.45).a*210.*inside;
}
vec3 window_sky(vec3 refl,vec3 p,float dist) {
	// Low-cost skyline reflection. It follows the ray, with no screen copy or extra viewport.
	float u=atan(refl.x,refl.z+0.0001)/PI+.46;
	float v=clamp(refl.y+0.0013*(p.y-24.),.01,.8);
	vec3 sky_t=mix(haze*1.13,mix(vec3(.30,.60,.90),vec3(.153,.424,.74),night),smoothstep(.0,.80,v));
	vec3 cloud=textureLod(air,hb_cloud_chart(refl),1.45).rgb;
	sky_t=mix(sky_t,vec3(.80,.87,.98)*(.7+cloud.g*.3),cloud.x*.68);
	float u2=u*18.+.009*(p.x+p.z);
	float h=rnd(vec2(floor(u2),.21));
	float shadow=1.-smoothstep(-.014,.015,refl.y+p.y*.002-h*h*.29);
	// SCN-12：白天照出来的对面楼也是浅蓝玻璃，不是深蓝灰。夜里压回原来的亮度。
	vec3 city_c=(vec3(.42,.58,.74)+vec3(.12,.13,.13)*h)*(1.-.51*night);
	float row=step(.77,fract(refl.y*13.+.4))*(1.-smoothstep(22.,65.,dist));
	city_c+=row*vec3(.047,.063,.095);
	vec3 reflection=mix(sky_t,city_c,shadow);
	if (dist<208. && !distant) {
		// Compare two reflected points against the baked skyline. The strip windows
		// move in perspective with the viewer and match the heights across the road.
		vec3 a=p+refl*34.;
		vec3 b=p+refl*67.;
		float z1=skyline(a.xz)-a.y;
		float z2=skyline(b.xz)-b.y;
		vec3 q=mix(b,a,smoothstep(-1.9,.44,z1));
		float hit=smoothstep(-1.7,.48,max(z1,z2));
		float line=1.-smoothstep(.09,.14,abs(fract(q.y*.283)-.5));
		float facet=rnd(floor(vec2((q.x+q.z)*.213,q.y*.286)));
		vec3 street=(vec3(.44,.60,.76)+vec3(.06,.07,.07)*facet+vec3(.08)*line)*(1.-.62*night);
		street+=vec3(.26,.19,.10)*night*step(.7,facet);
		vec3 rl=mix(sky_t,street,hit);
		reflection=mix(rl,reflection,smoothstep(91.,208.,dist));
	}
	return reflection;
}
vec3 local_light(vec3 c,vec3 field,float d) {
	vec3 direct=field.g*vec3(.52,.374,.235)+field.b*vec3(.199,.396,.57);
	direct*=vec3(.098,.116,.147)+c*.60;
	return direct*night*(.81+.52*rain)*(1.-smoothstep(208.,585.,d));
}
vec2 atlas_pos(vec2 uv,float k,vec2 slices) {
	return (vec2(mod(k,slices.x),floor(k/slices.x))+.007+fract(uv)*.986)/slices;
}
vec3 to_linear(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c,vec3(0.)),vec3(2.2));
#endif
}
void fragment() {
	vec3 c=dye;
	vec3 glow=vec3(0.);
	vec2 p=world_p.xz;
	float dist=distance(world_p,CAMERA_POSITION_WORLD);
	float glass=0.;
	float mask=1.;
	int id=int(tag+.5);
	vec2 dx=dFdx(UV);
	vec2 dy=dFdy(UV);
	vec3 ray=normalize(world_p-CAMERA_POSITION_WORLD);
	vec3 n=normalize(wn);
	// Use fixed axes on the smooth height field. Retain the facade's
	// actual orientation on the planar building surfaces.
	mat3 to_world=mat3(INV_VIEW_MATRIX);
	HbFace material=hb_face(world_p,id==1||id==67?vec3(0.,1.,0.)*to_world:NORMAL,to_world,dist);
	vec2 wuv=vec2(n.z*world_p.x-n.x*world_p.z,world_p.y);
	float shine=0.;
	hb_solar_cut=.0;
	if (id==0) {
		// Plain paint receives its surface below.
#ifdef HB_PAVING
	} else if (id==1) {
		c=distant ? vec3(.58,.63,.62) : land(p,dist,material);
		if (!distant) {
			vec3 field=texture(bounce_map,city_uv(p)).rgb;
			c*=1.-field.r*.20;
			glow=local_light(c,field,dist);
			glow+=c*vec3(.135,.168,.215)*night;      // SCN-12：白天的补光已在环境光里，这里只补夜里
		}
	} else if (id==67) {
		// 高度格边缘的岩石沿地层和节理取色。正面与侧面在同一标高
		// 接续，近景用崖面材质的成对法线，潮间带单独压低粗糙度。
		float h=world_p.y;
		vec3 coarse=texture(grain,p*.009+vec2(.0,h*.0013)).rgb-vec3(.494,.549,.4);
		vec3 grain_c=texture(grain,(p+vec2(h*.41,-h*.52))*.203).rgb-vec3(.494,.549,.4);
		vec3 split=texture(grain,(p+vec2(-h*.44,h*.24))*.036).rgb-vec3(.494,.549,.4);
		float wet=smoothstep(2.09,3.49,h+grain_c.g*.47+split.r*.48);
		float ratio=1.-smoothstep(254.,674.,dist);
		float slant=dot(p,vec2(.024,.0134))+.527*coarse.g+.65*coarse.r;
		float belt=smoothstep(3.7,6.94,h+split.g*1.81+coarse.r*3.);
		float turf=smoothstep(.492,.766,n.y+split.r*.239+grain_c.b*.176+coarse.g*.237);
		// 差异侵蚀，主层的上表面受光，层间与断面转折偏冷。
		float bed=h*.151+slant+split.r*.226+grain_c.g*.085;
		float strata=fract(bed);
		float broad=smoothstep(.091,.226,strata)*(1.-smoothstep(.631,.879,strata));
		float vein=smoothstep(.662,.795,strata)*(1.-smoothstep(.824,.928,strata));
		float shelf=1.+smoothstep(.906,.982,strata)-smoothstep(.038,.152,strata);
		float along=dot(p,vec2(.747,.853));
		float joint=along*.092+split.b*.308+coarse.g*1.057+h*.018-.123*strata;
		float x=fract(joint);
		float pocket=rnd(vec2(floor(joint),floor(bed)))*.116;
		float edge=1.-smoothstep(.009,.048,abs(x-.43));
		float plane=smoothstep(.439,.57,x)*(1.-smoothstep(.718,.975,x));
		float chips=ratio*(.079*broad+.128*vein-.087*shelf+.106*plane-.19*edge+pocket);
		vec3 rock=mix(vec3(.46,.52,.60),vec3(.78,.77,.75),
				clamp(.52+.30*coarse.b+split.g*.34+.08*grain_c.r+chips*.8,0.,1.));
		rock*=1.+chips*.20;
		vec3 leaves=mix(vec3(.34,.57,.28),vec3(.62,.78,.36),
				clamp(.53+coarse.r*.45+split.g*.42+grain_c.r*.10,0.,1.));
		vec3 sand=vec3(.90,.835,.70)*(.97+grain_c.g*.05+split.r*.06);
		vec2 guv=vec2(along+h*.177,-h+slant*1.61);
		vec2 du=dFdx(guv),dv=dFdy(guv);
		if(turf<.996) {
			// Stable cliff UVs do not hinge on each vertex normal.
			vec2 old=material.at,ux=material.dx,uy=material.dy;
			material.at=guv;
			material.dx=du;
			material.dy=dv;
			hb_dress(material,rock,28,6.78,.384,.45*(1.-turf));
			material.at=old;
			material.dx=ux;
			material.dy=uy;
			float plant=smoothstep(.489,.661,n.y*.61+coarse.r*.306+split.g*.713+grain_c.g*.184+vein*.123);
			rock=mix(rock,leaves*vec3(.86,.92,.82),plant*belt*.91);
			rock*=mix(vec3(.66,.76,.82),vec3(1.),wet);
			material.grit=mix(.278,material.grit,wet);
		}
		hb_dress(material,sand,29,4.12,.67,turf*(1.-belt));
		hb_dress(material,leaves,24,4.59,.30,.7*turf*belt);
		c=mix(rock,mix(sand,leaves,belt)*(.711+.289*wet),turf);
#endif
#ifdef HB_BLOCK
	} else if (id==68) {
		// 横木在低机位几乎和屏幕平行，按纹理足迹积分，避免缝线起波纹。
		vec2 size=vec2(5.42,.38);
		vec2 footprint=(abs(dx)+abs(dy))*size;
		vec2 v=UV*size;
		v.y+=floor(v.x)*.5;
		vec2 stretch=vec2(.682,.143);
		vec3 noise=textureGrad(grain,UV*stretch,dx*stretch,dy*stretch).rgb-.5;
		hb_dress(material,c,35,2.25,.203,.68);
		float end=paint_band(v.y+.004,.008,footprint.y);
		float split=paint_band(v.x+.028,.056,footprint.x);
		float near_plank=1.-smoothstep(.193,.78,footprint.x);
		float fixing=length(vec2(abs(fract(v.x)-.5)*.194,(abs(fract(v.y)-.5)-.447)*2.62));
		float pin=(1.-smoothstep(.009,.017,fixing))*(1.-smoothstep(.018,.16,footprint.x));
		c*=.98+noise.g*.05+.08*noise.r+.08*(rnd(floor(v))-.5)*near_plank-.32*max(split,end*near_plank);
		c=mix(c,vec3(.17,.13,.11),.61*pin);
		shine=.073;
	} else if (id==69) {
		vec3 sweep=vec3(sin(TIME*.72),0.,cos(TIME*.72));
		float light=pow(max(0.,dot(sweep,n)),6.);
		glow=c*(.43+1.4*light+.73*night);
	} else if (id==70) {
		// 帆脚加强条、缝线及蓝色罗盘。图案只按自己的帆面 UV 生成。
		vec2 dd=abs(dx)+abs(dy);
		float seam=paint_band(UV.y*12.+.009,.018,dd.y*12.);
		float line=paint_band(UV.x*6.+.006,.012,dd.x*6.);
		hb_dress(material,c,47,1.35,.169,.64);
		c*=.975-.149*seam-.081*line-.061*(1.-smoothstep(.012,.022,min(UV.y,1.-UV.y)));
		vec2 q=(UV-vec2(.501,.524))*vec2(.227,1.);
		float px=max(.0003,dd.y+dd.x*.224);
		float radius=length(q);
		float disk=1.-smoothstep(.051-px,.051+px,radius);
		float arc=abs(radius-.041);
		float rose=min(abs(q.x)*.56+abs(q.y)*1.16,abs(q.x)*1.16+abs(q.y)*.56);
		float needle=1.-smoothstep(.017-px,.017+px,rose);
		vec3 compass=mix(vec3(.092,.289,.383),vec3(.957,.749,.327),needle);
		compass+=vec3(.537,.47,.262)*(1.-smoothstep(.002,.003+px,arc));
		c=mix(c,compass,disk);
		glow=c*(.099+.047*max(.0,-n.y));
	} else if (id>=79 && id<=90) {
		bool banner=id<83;
		vec2 sheet=banner ? vec2(1.,8.) : vec2(4.);
		vec2 tc=atlas_pos(UV,tag-(banner ? 79. : 75.),sheet);
		c*=textureGrad(way,vec3(tc,0.),dx*.986/sheet,dy*.986/sheet).rgb;
		glow=c*((banner ? .268 : .173)+night*(banner ? .94 : 1.05));
	} else if (id>=98 && id<=109) {
		vec2 uv=vec2(.003+.994*UV.x,(tag-98.+.018+.964*UV.y)/12.);
		vec2 scale=vec2(.994,.964/12.);
		c*=textureGrad(way,vec3(uv,1.),dx*scale,dy*scale).rgb;
		glow=c*(.442+night*.58);
		shine=.194;
	} else if (id==91 || id==92) {
		float join=max(joint(p.x*1.42,.009),joint(p.y*1.42,.009));
		float margin=min(UV.y,id==91 ? 4.21-UV.y : 4.82-UV.y);
		hb_dress(material,c,id==91? 54:12,2.84,.43,.76);
		c*=1.-.09*join;
		if (id==91) { c*=.96+.07*step(.21,fract(UV.x)); }
		if ((id==91 || (p.x>1108.85 && p.y>1571.54 && p.y<1576.46)) && margin<.51) {
			c=mix(c,vec3(.99,.73,.23),ink(margin-.355,.118));
		}
		glow+=c*night*vec3(.31,.24,.168);
#endif
#ifdef HB_PAVING
	} else if (id==93) {
		float seam=joint(UV.x/.97,.006);
		hb_dress(material,c,3,1.52,.37,.95);
		c*=1.-.20*seam-.10*ink(UV.y-.954,.034);
	} else if (id==94) {
		vec3 noise=texture(grain,p*.45).rgb-.5;
		if (road_limit(UV)+noise.b*.16<.36) { discard; }
		c*=.97+noise.r*.06;
		glow=c*.192;
	} else if (id==95) {
		vec2 delta=UV-.5;
		float radius=length(delta);
		if (radius>.49) { discard; }
		float ridge=ink(radius-.427,.015)+ink(radius-.181,.012);
		vec2 weave=vec2(delta.x+delta.y,delta.x-delta.y);
		float knurl=max(joint(weave.x*16.,.18),joint(weave.y*16.,.18));
		c*=.86+.26*knurl+.30*ridge-.20*ink(radius-.462,.013);
		shine=.47;
	} else if (id==97) {
		float lip=step(.036,UV.x)*step(UV.x,.964)*step(.104,UV.y)*step(UV.y,.896);
		float slot=joint(UV.x*15.,.272)*lip*(1.-ink(UV.y-.5,.047));
		c*=1.24-slot*.87;
		shine=.54;
#endif
#ifdef HB_SOLID
	} else if (id==2 || id==13) {
		vec3 old=texture(grain,wuv*vec2(.065,.047)).rgb-.5;
		vec2 q=wuv*vec2(.72,1.46);
		q.x+=floor(q.y)*.5;
		float frame=max(joint(q.x,.007),joint(q.y,.012));
		int face=id==13 ? 30 : (c.r>c.b*1.17 ? 14 : (c.b>.52 ? 10 : 2));
		// SCN-12：顶点里的深灰蓝墙提成浅墙，白墙基本不动。墙上不叠噪点。
		c=c*.50+vec3(.445,.445,.44);
		hb_dress(material,c,face,id==13 ? 3.35 : 4.0,.49,.98);
		c*=1.+old.g*.04-frame*.05;
#endif
#ifdef HB_BLOCK
	} else if (id>=110 && id<=121) {
		// Roof coverage in local, normalized UV. Fibre and specularity use
		// metre-scaled projected coordinates so small units read at street level.
		vec3 sheet=textureGrad(folio,vec3(UV,tag-74.),dx,dy).rgb;
		if (id==121) {sheet=court_finish(UV,dx,dy,sheet);}
		c*=sheet;
		int cover=(id==111 || id==115 || id==119)?53:
			(id==112 || id==117 ? 38 : (id==121?54:3));
		hb_dress(material,c,cover,3.65,.062,.86);
		float edge=min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y));
		c*=.94+.06*smoothstep(.018,.132,edge);
		if (id!=121) {shine=(id==112 || id==117)?.326:.146;}
#endif
#ifdef HB_FLEET
	} else if (id==135 || id==136 || id==148) {
		// Interior furniture has actual depth. Warm the seats from the two
		// continuous ceiling rails, retaining cool reflected colour at the sill.
		if(id==136) {
			vec2 k=vec2(.725,.295);
			vec3 weave=textureGrad(folio,vec3(.25+.72*fract(UV.x),.68+.29*UV.y,60.),dx*k,dy*k).rgb;
			c*=.932+.227*weave-.19*joint(UV.x,.023);
		}
		int face=id==136?42:(id==148?53:54);
		hb_dress(material,c,face,1.23,.053,.675);
		if(id==148){
			float stripe=ink(abs(UV.y-.5)-.335,.012);
			c*=1.-.32*smoothstep(.3,.5,abs(UV.y-.5));
			c=mix(c,vec3(.76,.815,.81),stripe);
		}
		glow=c*vec3(1.,.93,.782)*(.24+.66*night);
	} else if (id==146) {
		vec2 k=vec2(.99,.159);
		vec2 tc=vec2(.005,.004)+fract(UV)*k;
		// Local UV.y indexes one of four strips in this sheet.
		tc.y+=.166667*min(3.,floor(UV.y));
		c=textureGrad(folio,vec3(tc,60.),dx*k,dy*k).rgb;
		glow=c*(.44+.42*night);
	} else if (id==147) {
		vec2 k=vec2(.215,.317);
		float handle=textureGrad(folio,vec3(vec2(.002,.672)+UV*k,60.),dx*k,dy*k).r;
		if(handle<.45){discard;}
		c*=handle;
		glow=c*vec3(.71,.66,.56)*(.61+.53*night);
	} else if (id==137) {
		vec2 k=vec2(.987,.472);
		vec2 local=vec2(dot(ray,cross(vec3(0.,1.,0.),n)),-ray.y);
		vec2 front=clamp(UV+.106*local,vec2(.012),vec2(.988))*k;
		c=textureGrad(folio,vec3(front,62.),dx*k,dy*k).rgb;
		glass=.53;
		glow=c*night*.33;
	} else if (id==138) {
		float gap=dye.r*.488;
		vec2 leaf=UV;
		leaf.x+=UV.x<.5 ? gap : -gap;
		vec4 panel=textureGrad(folio,vec3(leaf,61.),dx,dy);
		if(abs(UV.x-.5)<gap || panel.a>.49){discard;}
		c=panel.rgb;
		hb_dress(material,c,54,1.65,.031,.77);
		glow=c*night*.34;
#endif
#ifdef HB_SOLID
	} else if (id>=139 && id<=144) {
		float y0=.0;
		vec2 span=vec2(.98,.217);
		if(id==139){
			y0=dye.g>.5 ? .764 : .518;
		} else if(id<142) {
			y0=id==140 ? .012 : .254;
			if(dye.r<.01){span=vec2(.184,.176);y0+=.006;}
		} else if(id<144) {
			y0=id==142 ? .484 : .642;
			span.y=.141;
		} else {
			y0=.812;
			span.y=.168;
		}
		vec2 tc=vec2(span.x<.5?.037:.009,y0)+UV*span;
		c=textureGrad(folio,vec3(tc,id==139 ? 62. : 63.),dx*span,dy*span).rgb;
		glow=c*((id==139 || id==142 || id==143) ? (.595+.646*night) : (.191+.761*night));
		shine=.204;
#endif
#ifdef HB_BLOCK
	} else if (id==145) {
		vec2 q=UV*vec2(45.98,4.195);
		vec2 s=q/vec2(.625,.63);
		float edge=q.y;
		c=vec3(.77,.76,.745)*(1.+.03*(rnd(floor(s))-.5));
		hb_dress(material,c,18,3.48,.315,.882);
		c*=1.-.13*max(joint(s.x,.011),joint(s.y,.012));
		c=mix(c,vec3(.25,.314,.341),1.-smoothstep(.092,.122,edge));
		float tactile=ink(edge-.387,.177);
		vec2 bump=fract(q/.061)-.5;
		float studs=(1.-smoothstep(.195,.33,length(bump)))*(1.-smoothstep(5.,13.,dist));
		vec3 gold=vec3(.93,.745,.27)*(.96+.20*bump.y*studs+.05*studs);
		c=mix(c,gold,tactile);
		// The two pairs of doors are +/- 3.36 m from each car centre.
		float station=abs(mod(q.x-22.99+6.18,12.36)-6.18)-3.36;
		float board=ink(station,.824)*ink(edge-.903,.239);
		c=mix(c,vec3(.013,.536,.574),board);
		float tip=ink(abs(station)-(edge-.83)*.86,.058)*step(.826,edge)*step(edge,1.026);
		float strip=max(ink(station,.048),ink(abs(station)-.675,.058));
		float wait=ink(abs(station)-.68,.036)*ink(edge-1.597,.468);
		c=mix(c,vec3(.951,.944,.897),max(wait,max(strip,tip)*board));
		c*=1.-.33*ink(edge-3.83,.413);
		// 灯带沿站台每 5.7 米布置，脚下保持同一组灯光节奏。背后立柱和座椅压暗地面。
		float strip_x=abs(mod(q.x-22.99,5.7)-2.85);
		float strip_light=1.-smoothstep(2.24,3.22,strip_x);
		float seat=1.-smoothstep(1.76,2.34,abs(abs(q.x-22.99)-10.5));
		float shade=seat*(1.-smoothstep(.36,.84,abs(edge-2.86)));
		float falloff=exp(-.362*(edge-1.421)*(edge-1.421));
		c*=1.-shade*.2;
		glow=c*vec3(.992,.934,.832)*(.214+.276*night+falloff*(.068+.178*strip_light));
		material.grit=mix(material.grit,.48,.569*falloff);
#endif
#ifdef HB_PAVING
	} else if (id==130 || id==134) {
		// 0.96 m side margins, 2.94 m stalls. Keep the markings tied to
		// the triangle-clipped asphalt even on the diagonal of a slope.
		bool entry=id==134;
		float count=floor(dye.r*255.+.5);
		vec2 extent=entry ? vec2(2.,1.) : vec2(count+1.92/2.94,11.85/6.28);
		vec2 q=(1.-UV)*extent-(entry ? vec2(0.) : vec2(.96/2.94,.42/6.28));
		float slot=entry ? floor(q.x)+10. : floor(q.x);
		float layer=floor(slot/6.);
		vec2 tile=vec2(mod(slot,3.),mod(floor(slot/3.),2.));
		vec2 page=vec2(1./3.,.5);
		vec2 tile_uv=vec2(fract(q.x),q.y);
		// Left-hand entrance, right-hand exit.
		if(entry && q.x>1.) {tile_uv=1.-tile_uv;}
		vec2 uv=(tile+.011+clamp(tile_uv,vec2(0.),vec2(1.))*.978)*page;
		vec3 strokes=textureGrad(folio,vec3(uv,56.+clamp(layer,0.,1.)),dx*extent*page,dy*extent*page).rgb;
		if (q.y<0. || q.y>1. || q.x<0. || (!entry && q.x>=count)) {strokes=vec3(0.);}
		c=hb_stock ? hb_swatch(material,0,3.44).rgb : vec3(.459,.467,.49);
		float edging=entry ? 5.44*min(UV.x,1.-UV.x) :
			min(min(UV.x,1.-UV.x)*(count*2.94+1.92),11.85*(1.-UV.y));
		float tape=entry ? max(ink(edging-.27,.064),ink((UV.x-.5)*5.44,.073)) : ink(edging-.43,.064);
		c*=.86+.14*smoothstep(.0,.38,edging);
		c=mix(c,vec3(.06,.51,.46),strokes.b*.89);
		c=mix(c,vec3(.994,.714,.207),strokes.g);
		c=mix(c,vec3(.885,.89,.885),max(tape,strokes.r)*.95);
		vec3 field=texture(bounce_map,city_uv(p)).rgb;
		c*=1.-field.r*.20;
		glow=local_light(c,field,dist)+c*vec3(.135,.168,.215)*night;
#endif
#ifdef HB_BLOCK
	} else if (id>=131 && id<=133) {
		vec2 scale=vec2(id==131 ? 1. : .49,1.);
		vec2 uv=UV*scale+vec2(id==131 ? 0. : (id==132 ? .005 : .505),0.);
		c=textureGrad(folio,vec3(uv,id==131 ? 58. : 59.),dx*scale,dy*scale).rgb;
		hb_dress(material,c,54,1.52,.026,.84);
		glow=c*(id==131 ? .29+.89*night : .10+.39*night);
	} else if (id==129) {
		c*=textureGrad(folio,vec3(UV,55.),dx,dy).rgb;
		hb_dress(material,c,54,1.71,.021,.87);
	} else if (id==3) {
		int cover=c.b<.39 ? 53 : (c.b>.74 ? 61 : 3);
		c=c*.8+vec3(.17);
		hb_dress(material,c,cover,5.0,.30,.97);
		c*=1.-.05*max(joint(UV.x*.45,.008),joint(UV.y*.45,.008));
	} else if (id==5) {
		c=deck(UV,material);
		float flood=pow(max(0.,cos((UV.y-23.)*.216662)),2.)*.32+.2;
		glow=c*vec3(.37,.322,.248)*night*flood;
#endif
#ifdef HB_SOLID
	} else if (id==6) {
		glow=c*(.14+night*1.14);
	} else if (id==7) {
		c=mix(c,vec3(.42,.66,.86),.45);      // SCN-12：深色窗格提成天蓝玻璃
		hb_dress(material,c,48,2.9,.20,.72);
		glass=.73;
	} else if (id==8) {
		int enamel=hb_enamel(c);
		c+=vec3(.17,.18,.19)*(1.-smoothstep(.30,.58,max(c.r,max(c.g,c.b))));      // SCN-12：深灰蓝的线脚提亮一档，浅色的不动
		hb_dress(material,c,enamel,1.83,.094,.93);
		shine=.41;
		// At the end of the mullion range the sloped roof still has the
		// inset blue-glass collector, cap rails and standing seams of the loft.
		if(n.y>.76 && n.y<.99 && min(min(dye.r,dye.g),dye.b)>.87) {
			vec2 lip=abs(UV-.5);
			vec2 box=vec2(.395,.353);
			float reveal=1.-smoothstep(-.008,.011,max(lip.x-box.x,lip.y-box.y));
			float rib=paint_band((UV.x-.105)*7.594+.027,.054,7.594*(abs(dx.x)+abs(dy.x)));
			float joint_y=paint_band((UV.y-.147)*4.25+.012,.024,4.25*(abs(dx.y)+abs(dy.y)));
			vec3 panels=mix(vec3(.30,.50,.70),vec3(.46,.70,.86),UV.y);
			panels=mix(panels,vec3(.553,.654,.69),max(rib,joint_y));
			float panel=smoothstep(93.,189.,dist)*reveal;
			c=mix(c,panels,panel);
			shine-=.19*panel;
		}
	} else if (id==12) {
		c=c*.6+vec3(.34);
		hb_dress(material,c,38,1.94,.10,.91);
		float l=fract(UV.y*11.0);
		c*=mix(.90,1.04,step(.43,l))-.05*joint(UV.x*1.3,.023);
	} else if (id==14) {
		c=mix(c,vec3(.93,.90,.79),step(.5,fract(UV.x)));
#endif
#ifdef HB_PAVING
	} else if (id==4 || id==10 || id==15 || id==60) {
		vec3 noise=texture(grain,p*.43).rgb-.5;
		if (id==10) {
			mask=paint_band(UV.x*16.+.54,.54,16.*(abs(dx.x)+abs(dy.x)));
		} else if (id==15) {
			float border=min(min(UV.x,UV.y),min(1.-UV.x,1.-UV.y));
			vec2 phase=vec2(UV.x+UV.y,UV.x-UV.y)*6.;
			vec2 aa=6.*(abs(vec2(dx.x+dx.y,dx.x-dx.y))+abs(vec2(dy.x+dy.y,dy.x-dy.y)));
			float slash=paint_band(phase.x+.042,.084,aa.x);
			float back=paint_band(phase.y+.042,.084,aa.y);
			mask=max(ink(border,.014),1.-(1.-slash)*(1.-back));
		} else if (id==60) {
			float x=abs(UV.x-.5);
			float y=UV.y;
			mask=max(step(x,.10)*step(y,.78),step(x,(1.-y)*1.35)*step(.64,y));
		}
		c*=.97+noise.r*.05;
		if (night>.05) { glow=local_light(c,texture(bounce_map,city_uv(p)).rgb,dist); }
		if (id==10 || id==15) {
			mask=clamp(mask+noise.b*.142*mask*(1.-mask),0.,1.);
			if(mask<.008) {discard;}
			if(mask<.994) {
				// Match the pavement below the decal, including the street's
				// local dusk response. Avoid a second transparent geometry pass.
				vec3 field=texture(bounce_map,city_uv(p)).rgb;
				vec3 base=land(p,dist,material)*(1.-field.r*.20);
				vec3 fill=local_light(base,field,dist)+base*vec3(.135,.168,.215)*night;
				c=mix(base,c,mask);
				glow=mix(fill,glow,mask);
			}
		} else if (mask+noise.b*.22<.37) {discard;}
#endif
#ifndef HB_PAVING
#ifdef HB_BLOCK
	} else if (id==4) {
		c*=.97;
		if (night>.05) { glow=local_light(c,texture(bounce_map,city_uv(p)).rgb,dist); }
#endif
#endif
#ifdef HB_SOLID
	} else if ((id>=16 && id<32) || (id>=122 && id<=128)) {
		vec2 s=fract(UV);
		bool annex=id>=122;
		float page=annex ? tag-74. : tag-16.;
		vec4 px=textureGrad(folio,vec3(s,page),dx,dy);
		float wall_id=floor(dot(n.xz,p)+.365);
		float tone=hb_dwell(floor(UV),vec2(wall_id,tag));
		glass=px.a;
		// SCN-12：顶点色只管色相。把它的亮度提到接近满，楼的明暗由窗墙图本身决定，背光面不再发灰发闷。
		c*=mix(1.,.98/max(.30,max(c.r,max(c.g,c.b))),.72);
		c*=px.rgb*(1.+glass*(tone-.5)*.30);
		int facade=id==22 || id==29 ? 5 : (id==24 ? 14 : (id==19 || id==21 ? 7 : (id==20 ? 52 : (id==31 ? 61 : 12))));
		if (annex) {
			facade=id==125?5:(id==122?43:(id==124 || id==127 ? 7 : 54));
		}
		hb_dress(material,c,facade,hb_course(facade),annex?.11:.33,(1.-glass)*(id==30 ? .0 : .90));
		if (dist<160.) {
			float shadow=1.-smoothstep(.0,.072,fract(UV.y));
			c*=1.-.06*shadow;
		}
		int style=annex ? ((id==122 || id==123 || id==128) ? 1 : 4) : id-16;
		if(annex&&id!=126) {
			// Glazed fins and balcony lips cast a slightly cooler shadow under each sill.
			c*=1.-vec3(.14,.13,.10)*(1.-smoothstep(.022,.181,s.y));
		}
		hb_room(c,glow,style,s,dx,dy,ray,n,tone,glass,night,dist,distant);
#endif
#ifdef HB_BLOCK
	} else if ((id>=32 && id<40) || (id>=71 && id<=78)) {
		float i=tag-(id>=71 ? 63. : 32.);
		vec2 uv=fract(UV);
		vec4 face=textureGrad(bays,vec3(uv,i),dx,dy);
		float stripe=1.-smoothstep(.223,.257,uv.y);
		float aperture=smoothstep(.46,.77,face.a);
		if(aperture>.075 && dist<51. && !distant) {
			vec2 offset=hb_recess(ray,n)*vec2(.012,.024)*aperture;
			vec2 st=clamp(uv+offset,vec2(.01,.277),vec2(.99,.963));
			vec4 shelf=textureGrad(bays,vec3(st,i),dx,dy);
			float amount=aperture*smoothstep(.51,.84,shelf.a)*(1.-smoothstep(24.,51.,dist));
			face.rgb=mix(face.rgb,shelf.rgb,amount);
		}
		c*=face.rgb;
		float inside=clamp(stripe+face.a*1.1,.09,1.);
		glow=c*mix(.05,.237,inside)+c*night*mix(.176,1.102,inside);
		if (id==74) {glow*=.26;}
		glass=.302*aperture;
#endif
#ifdef HB_SOLID
	} else if (id>=40 && id<56) {
		c*=textureGrad(folio,vec3(fract(UV),tag-24.),dx,dy).rgb;
		glow=c*(.312+night*.938);
#endif
#ifdef HB_FLEET
	} else if (id==62) {
		float model=floor(fract(dot(floor(MODEL_MATRIX[3].xz),vec2(.1363,.813)))*4.);
		c*=textureGrad(folio,vec3(UV,32.+model),dx,dy).rgb;
		glow=c*(.331+night*.951);
		glass=.181;
#endif
#ifdef HB_SOLID
	} else if (id>=63 && id<=66) {
		float group=(id==63 || id==65) ? signal_state.x : signal_state.y;
		float m=id<65 ? UV.x*3. : UV.y*2.;
		vec2 lamp=vec2(fract(m)-.5, (id<65 ? UV.y : UV.x)-.5);
		float k=floor(m);
		vec3 lamp_c=k==0. ? vec3(.18,1.,.69) : (k==1. ? vec3(1.,.67,.02) : vec3(1.,.18,.074));
		bool on=abs(group-k)<.25;
		if (id>=65) {
			on=(k<.5)==(group<1.5);
			lamp_c=k<.5 ? vec3(1.,.21,.08) : vec3(.22,1.,.72);
		}
		float lamp_mask=1.-smoothstep(.305,.39,length(lamp));
		c=mix(vec3(.078,.106,.13),lamp_c*(on ? .84 : .19),lamp_mask);
		if (on) { glow=lamp_c*lamp_mask*(.63+night*.50); }
#endif
	}
	if (id==0 || id==9 || id==11 || id==14 || id==59 || id==95 || id==97) {
		int finish=id==0 ? (c.r>c.b*1.33 && c.r>c.g*1.09 ? 33 : 54) : (id==9 ? 0 : (id==11 ? 42 : 41));
		hb_dress(material,c,finish,id==9?3.2:1.55,.055,id==14?.35:.73);
	}
#ifdef HB_SOLID
	if (glass>.04) {
		vec3 dir=reflect(ray,n);
		float fres=pow(1.-clamp(dot(-ray,n),0.,1.),3.);
		vec3 bounce=window_sky(dir,world_p,dist);
		if(!distant && abs(n.y)<.32) {
			bounce=hb_avenue(world_p,dir,bounce,fres,night,dist);
		}
		float k=glass*(.74+.20*fres)*(1.-.765*night);
		if ((id>=16 && id<30) || (id>=122 && id<=128)) {
			k*=mix(.796+.422*fres,1.,smoothstep(44.,132.,dist));
		}
		c=mix(c,bounce,k);
		glow+=bounce*k*.31;
		shine=glass*.53;
	}
#endif
	if (shine>.0) {
		float rim=1.-abs(dot(n,ray));
		c+=vec3(.11,.17,.23)*shine*rim*rim;
	}
	// Only the unobstructed portions of the bay have long-range sun visibility.
	bool ground=id==1 || id==4 || id==10 || id==15 || id==60 || id==93 || id==130;
	bool walls=id==2 || id==3 || (id>=16 && id<32);
	float beyond=smoothstep(.814,1.011,-VERTEX.z/max(1.,solar_beam.w));
	if((ground || walls) && beyond>.001 && !distant && night<.961) {
		float occlusion=hb_street_shadow(city_uv(p),world_p.y,solar_beam.xyz,ground ? 1. : .0);
		hb_solar_cut=occlusion*beyond*(1.-night)*(.997-.45*rain);
		if(walls) { hb_solar_cut*=.843*(1.-.46*glass); }
	}
	ALBEDO=to_linear(clamp(c,vec3(.002),vec3(1.)));
	NORMAL=hb_polish(NORMAL,material);
	ROUGHNESS=max(.135,mix(min(material.grit,1.-shine),.166,glass)*(1.-rain*.34*glass));      // SCN-13：雨天只有玻璃更亮，地面和墙不反光
	METALLIC=material.alloy*.36+.155*glass;
	SPECULAR=.04+.39*glass+.21*rain*glass;
	EMISSION=to_linear(clamp(glow,vec3(0.),vec3(1.8)));
	HB_CAP
}
