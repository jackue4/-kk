// 远岸按真实坐标取车道、窗层和街灯。壳体沿相机射线投影，透视差和岸线保持不变。
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform float range_m = 700.;
uniform float start_m = 650.;
uniform sampler2D grove : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zones : filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D bounce_map : filter_linear_mipmap, repeat_disable;
#include "res://content/map_shibuya/shaders/hb_reach.gdshaderinc"
uniform vec3 lit=vec3(1.13,1.105,1.065);
uniform vec3 shade=vec3(.635,.715,.875);
uniform vec3 sun_dir=vec3(.5,.65,.5);
uniform vec3 mist=vec3(.665,.84,.985);
uniform float night=0.;
varying vec4 true_p;
varying vec3 ramp;
varying vec3 real_n;
varying flat float category;
varying vec2 tile;
// 航线两端为半圆，TIME 默认回绕一轮正好跑完五圈。
// 尾流逐排取同一路线的前一小段，转弯时浪痕仍跟着船走。
vec4 passage(float clock, float offset) {
	float r=109.;
	float half_run=1625.;
	float side=half_run*2.+PI*r;
	float s=mod(clock*(2.*side)+offset,side*2.);
	float sign_=1.;
	if(s>=side){s-=side;sign_=-1.;}
	if(s<half_run*2.) {
		return vec4(s-half_run,-r,1.,0.)*sign_;
	}
	float angle=(s-2.*half_run)/r;
	vec2 axis=vec2(cos(angle),sin(angle));
	return vec4(half_run+axis.y*r,-axis.x*r,axis)*sign_;
}
void vertex() {
	if(UV2.x>=200.) {
		float slot=floor((UV2.x-200.)*.1);
		float part=UV2.x-200.-slot*10.;
		float phase=TIME/720.+.337+.25*slot;
		vec4 path=passage(phase,part==2.?VERTEX.x:0.);
		mat2 angle=mat2(path.zw,vec2(-path.w,path.z));
		vec2 delta=VERTEX.xz-vec2(0.,2254.);
		if(part==2.) {
			delta.x=0.;
		} else {
			float bob=sin(TIME*1.5707963+slot);
			VERTEX.y+=bob*(.137+.009*delta.x);
			if(part==4.) {delta.y+=UV.x*.57*sin(TIME*6.283185+delta.x*2.6);}
		}
		VERTEX.xz=path.xy+angle*delta+vec2(0.,2254.);
		VERTEX.y+=2.;
		NORMAL.xz=angle*NORMAL.xz;
	}

	if(UV2.x==163.) {
		// 三叶风机。叶根共用旋转中心，整架风机的转速由位置决定。
		vec2 axis=VERTEX.xy-UV;
		float a=TIME*(.796+.122*sin(axis.x*.079));
		VERTEX.xy=axis+mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*UV;
	}
	vec3 ray=VERTEX-CAMERA_POSITION_WORLD;
	float d=length(ray);
	float cut=range_m*.915;
	// 假如高档视距远大于切换距离，近景仍在的区间将简模放在实景后面。
	float k=d>cut ? (cut+.070*range_m*(1.-cut/d))/d : 1.+min(2.,.17*(cut-d))/max(4.,d);
	if(d<=cut && max(abs(VERTEX.x),abs(VERTEX.z))>2070.){k=1.;}
	true_p=vec4(VERTEX,1.)*k;
	VERTEX=CAMERA_POSITION_WORLD+ray*k;
	real_n=NORMAL;
	category=UV2.x>=200.?200.+mod(UV2.x,10.):UV2.x;
	highp float rgb=UV2.y;
	highp float r=floor(rgb/65536.);
	highp float g=floor((rgb-r*65536.)/256.);
	ramp=vec3(r,g,rgb-r*65536.-g*256.)/255.;
	tile=UV*k;
}
float hash12(vec2 p) {
	vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
// 把每格窗带按像素覆盖积分，飞行中远处不闪烁。
vec2 stripe(vec2 p, vec2 width, vec2 fill) {
	vec2 a=p-.5*width;
	vec2 b=p+.5*width;
	vec2 x=floor(a)*fill+min(fract(a),fill);
	vec2 y=floor(b)*fill+min(fract(b),fill);
	return clamp((y-x)/max(width,vec2(.001)),vec2(0.),vec2(1.));
}
void fragment() {
	vec3 p=true_p.xyz/max(true_p.w,.001);
	vec2 uv=tile/max(true_p.w,.001);
	vec2 street=(p.xz-vec2(-64.,1280.))/vec2(1920.,640.);
	vec2 area=max(fwidth(uv),vec2(.001));
	vec2 dx=dFdx(street),dy=dFdy(street);
	float d=distance(p,CAMERA_POSITION_WORLD);
	vec2 metre=max(vec2(.027),fwidth(p.xz));
	bool offshore = max(abs(p.x),abs(p.z))>2070.;
	if(d<start_m && !offshore){discard;}
	vec3 n=normalize(real_n);
	vec3 color=ramp;
	vec3 extra=vec3(0.);
	float facing=dot(n,sun_dir);
	float key=smoothstep(-.06,.28,facing);
	if(category>=200.) {
		if(category==202.) {
			float side=abs(uv.y*2.-1.);
			vec3 w=textureLod(grain,p.xz*.0079+TIME*vec2(0.,-.007),1.6).rgb;
			float arc=1.-smoothstep(.0,.242,abs(side-.742+.147*w.r));
			float bow=smoothstep(.407,.682,w.g+.233*arc-.118*uv.x);
			float prop=1.-smoothstep(.0,.381,side);
			float jet=(1.-smoothstep(.27,.92,uv.x))*(.177+.801*prop);
			float foam=.743*arc*bow+jet+w.b*.407-.254*uv.x;
			if(foam<.44+.361*smoothstep(.62,.977,uv.x)){discard;}
			color=mix(vec3(.186,.522,.659),vec3(.904,.976,.977),clamp(.26*arc+.44*jet+.58*w.r,0.,1.));
			key=.64;
		} else if(category==201.) {
			vec2 pane=stripe(uv,area,vec2(.849,.886));
			float arch=pane.x*pane.y;
			color=mix(vec3(.36,.40,.43),mix(vec3(.50,.76,.90),vec3(.26,.44,.62),smoothstep(.18,.61,uv.y)),arch);
			extra=night*arch*vec3(.934,.528,.26);
		} else if(category==203.) {
			extra=night*color;
		} else if(category==204.) {
			color=mix(color,vec3(.974,.981,.914),1.-smoothstep(.178,.204,length(uv-vec2(.56,.51))));
		}
	} else if(category==162. || category==165.) {
		// 以山坡法线定大明暗，树冠的法线只控制同一色带里的层次。SCN-12：清爽的草绿，背光坡也不发黑。
		vec2 coord=p.xz-n.xz*p.y*.56;
		float lod=clamp(log2(max(d*.00179,.33)),0.,3.36);
		vec3 w=textureLod(grain,coord*.000284,.8).rgb;
		vec3 field=textureLod(grain,coord*.000069,0.).rgb;
		vec4 top=textureLod(grove,coord*.00246,lod);
		if(category==165.) {
			vec2 plane=vec2((p.x-p.z)*.00241+p.z*.0041,p.y*.00172);
			top=textureLod(grove,plane,lod*.76);
			float canopy=.56*top.b+.44*textureLod(grove,vec2(plane.x,p.y*.00003),lod*.76).b;
			if(uv.y<.079+.65*(1.-canopy)+.149*w.b){discard;}
			facing=.767-uv.y*.532;
		}
		vec2 facet=top.rg*2.-1.;
		float sunlit=dot(facet,sun_dir.xz)+sun_dir.y*sqrt(max(1.-dot(facet,facet),0.));
		float open_sky=smoothstep(.16,.84,facing+.286*(field.g-.53)+.316*(w.g-.58));
		float clump=.395*top.a+.321*field.b+.284*w.r;
		vec3 moss=mix(vec3(.24,.46,.28),vec3(.42,.62,.29),clamp((clump-.14)*1.43,0.,1.));
		vec3 leaf=mix(vec3(.35,.58,.32),vec3(.58,.75,.34),clamp((clump-.17)*1.34,0.,1.));
		float shade_patch=smoothstep(.34,.679,field.g-.27*w.r);
		float sunshine=smoothstep(.34,.744,.49*sunlit+.51*top.b)*open_sky;
		vec3 wood=mix(moss,leaf,sunshine*.79+.127*open_sky);
		wood*=.86+.18*top.b+.05*shade_patch;
		key=.24+.70*open_sky*(1.-.34*shade_patch);
		vec3 rock=mix(vec3(.42,.50,.58),vec3(.74,.75,.77),.41*open_sky+.59*w.r);
		float bluff=smoothstep(.715,.96,n.y+.284*(w.b-.467)+.19*(top.b-.41));
		float bank=smoothstep(6.,23.,p.y);
		bluff*=.371+.629*bank;
		color=category==165.?wood:mix(rock,wood,bluff);
		float shore=smoothstep(2.,5.6+w.r*4.,p.y);
		color=mix(vec3(.90,.84,.70),color,shore);
		color=mix(color,vec3(.641,.83,.845),1.-smoothstep(.71,2.694+.274*w.r,p.y));
		color*=1.-.52*night;
	} else if(category==166.) {
		float off=abs(p.x-2680.);
		float ink=1.-smoothstep(.21,.28+metre.x*.54,min(abs(off-12.7),abs(off-.31)));
		float dash=step(.56,fract(p.z*.0578))*(1.-smoothstep(.11,.15+metre.x*.51,abs(off-6.5)));
		color=mix(vec3(.459,.467,.49),vec3(.854,.875,.811),max(ink,dash)/(1.+3.*metre.x));
	} else if(category==167.) {
		float seam=abs(fract(p.z/34.)-.5)*34.;
		float line=1.-smoothstep(.65,1.05+metre.y*.48,seam);
		color*=1.-.29*line;
		float lip=smoothstep(42.5,43.5,p.y);
		color=mix(color,vec3(.863,.914,.934),lip*.79);
		extra=(vec3(.313,.574,.818)*lip*.63+vec3(1.,.791,.445)*line)*night;
	} else if(category==164.) {
		extra=night*vec3(.945,.592,.265);
	} else if(category==1.) {
		vec4 block=textureGrad(zones,street,dx,dy);
		vec3 lamps=textureGrad(bounce_map,street,dx,dy).rgb;
		float verge=smoothstep(.483,.531,block.r);
		vec3 ground=mix(vec3(.76,.75,.73),vec3(.48,.66,.32),smoothstep(.23,.88,block.b));
		vec3 pavement=mix(vec3(.459,.467,.49),vec3(.907,.886,.786),1.16*max(.0,block.a-.502));
		color=mix(pavement*(1.-.30*night),ground*(1.-.16*night),verge)*(.98-.22*lamps.r-.10*max(.0,.502-block.a));
		if(night<.97) {key*=1.-hb_street_shadow(street,p.y,sun_dir,1.)*(1.-night);}
		extra=(vec3(.621,.365,.138)*lamps.g+vec3(.155,.481,.714)*lamps.b)*night*.55;
	} else if(category==67.) {
		float grain_y=textureLod(grain,p.xz*.013,2.).g;
		color=mix(vec3(.90,.83,.69),mix(vec3(.56,.62,.66),vec3(.40,.62,.30),smoothstep(.62,.83,n.y)),smoothstep(2.,6.,p.y));
		color*=.92+.12*grain_y;
	} else if(category>=16. && category<32.) {
		bool glass=category==17. || category==18. || category==23.;
		vec2 panes=stripe(uv,area,glass?vec2(.963,.916):vec2(.696,.593));
		float win=panes.x*panes.y;
		float rim=.94+.07*smoothstep(14.,76.,p.y);
		vec3 reflect_sky=mix(vec3(.42,.62,.80),vec3(.54,.78,.93),smoothstep(11.,96.,p.y))*(1.-.3*night);
		// SCN-12：壳体顶点色只有六成亮，先提成浅墙（留住一点色差），再开天蓝的窗。
		color=glass ? color*.6+vec3(.36,.38,.40) : color*.55+vec3(.42,.425,.43);
		color=mix(color,reflect_sky,win)*rim;
		float seed=hash12(floor(uv)+vec2(category*13.8,category));
		float detail=1.-smoothstep(.35,1.7,max(area.x,area.y));
		vec3 lamps=mix(vec3(.179,.472,.652),vec3(.992,.694,.286),smoothstep(.396,.62,seed));
		extra=mix(vec3(.118,.103,.085),lamps*smoothstep(.637,.773,seed),detail)*win*night*.79;
	} else if(category==0. && n.y>.89) {
		color*=1.02+.08*textureLod(grain,p.xz*.046,3.).g;
	}
	color=color*mix(shade,lit,key)+extra;
	vec3 haze=mix(mist*vec3(.95,.985,1.),vec3(.122,.179,.302),night*.87);
	// SCN-12：浓度和近处的引擎雾接上，换成壳体的那一圈不再突然发灰。
	float diffusion=1.-exp(-max(d-105.,.0)*.00030);
	if(offshore) {
		float valley=1.-smoothstep(20.,210.,p.y);
		float air=.000216*(.89+.25*valley);
		diffusion=1.-exp(-max(d-160.,0.)*air);
		haze*=mix(vec3(.86,.95,1.),vec3(1.),valley)*(1.-.07*night);
		if(category>=16. && category<32.) { color*=1.-.265*night; }
	}
	color=mix(color,haze,diffusion);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO=color;
#else
	ALBEDO=pow(max(color,vec3(.0)),vec3(2.2));
#endif
	HB_CAP_GLOW
}
