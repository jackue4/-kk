// SCN-05 距离压缩的城市远景。投影保留原来每条视线，地面采样和楼层在真实世界空间计算。
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/city_coast/hb_meadow.gdshaderinc"
uniform bool srgb_in = true;
uniform float cam_far = 700.0;
uniform float street_start = 0.0;
uniform vec3 haze = vec3(.665,.84,.985);
uniform vec3 sun_dir = vec3(.4,.6,.3);
uniform vec3 c_lit = vec3(1.13,1.105,1.065);
uniform vec3 c_shade = vec3(.635,.715,.875);
uniform float night = 0.0;
uniform sampler2D field : filter_linear_mipmap, repeat_disable;
uniform bool field_on = false;
uniform sampler2D zone : filter_linear, repeat_disable;
uniform sampler2D weathering : filter_linear_mipmap, repeat_enable;
uniform sampler2D shore_map : filter_linear, repeat_disable;
varying vec4 v_real;
varying vec3 v_n;

void vertex() {
	vec3 p=VERTEX-CAMERA_POSITION_WORLD;
	float z=length(p);
	float cut=cam_far*.915;
	float k=z>cut?(cut+cam_far*.070*(1.0-cut/z))/z:1.0;
	// 携带缩放因子，抵消压缩后的透视插值，防止远景道路转动时扭曲。
	v_real=vec4(VERTEX,1.)*k;
	v_n=NORMAL;
	VERTEX=CAMERA_POSITION_WORLD+p*k;
}

void fragment() {
	vec3 w=v_real.xyz/max(.0001,v_real.w);
	float d=length(w-CAMERA_POSITION_WORLD);
	vec3 dir=normalize(v_n);
	vec2 tc=(w.xz+2048.)/4096.;
	// SCN-12：底图的林地和道路偏暗，先提一层再用，远山是清爽的草绿，不是墨绿。
	vec3 plate=texture(field,tc).rgb*.92+.19;
	float facing=dot(dir,sun_dir);
	float lit=smoothstep(-.04,.25,facing);
	vec3 al=COLOR.rgb;
	if (field_on) {
		if (UV.x<.5) {
			// 山体留树丛亮面，压低市中心铺装以托出天际线。
			float hill=smoothstep(19.,116.,w.y);
			float floor_dim=.104*smoothstep(.45,1.,night)*step(max(abs(w.x),abs(w.z)),957.);      // 夜里城里的路面跟近处一起暗
			al=mix(plate*.91-floor_dim,plate*vec3(.92,1.10,.82),hill);
			al=mix(al,vec3(.64,.70,.72),.42*(1.-smoothstep(.05,.52,dir.y)));
			if (abs(w.x)>957. || abs(w.z)>957.) {
				// 共用海水距离和岩、砂、铺装遮罩。起伏大的岬角不用简模的离水高度猜沙滩。
				float q=textureLod(shore_map,tc,0.).r*2.-1.;
				float inland=-sign(q)*q*q*200.;
				if (inland<-.37 && w.y<6.6) { discard; }
				vec3 cover=textureLod(zone,tc,0.).rgb;
				float noise=textureLod(weathering,w.xz*.047+.3,3.4).r;
				float sand=smoothstep(.292,.682,cover.r);
				vec3 shore=mix(vec3(.88,.80,.65),vec3(.91,.87,.74),smoothstep(.39,.57,noise));
				shore*=mix(vec3(.82,.82,.84),vec3(1.),smoothstep(5.,13.,inland));
				al=mix(al,vec3(.74,.76,.80),smoothstep(.35,.59,cover.g));
				al=mix(al,shore,sand);
				al=mix(al,vec3(.76,.75,.73),smoothstep(.46,.64,cover.b)*smoothstep(.51,.71,dir.y));
				if(w.x< -936. && w.x> -1156. && w.z>967. && w.z<1044.) {
					float walk=1.-smoothstep(1.28,2.61,winds_path(w.xz));
					al=mix(al,vec3(.798,.683,.474),walk*smoothstep(-1156.,-1142.,w.x));
				}
				if(abs(abs(w.x)-835.)<111. && abs(w.z-1024.)<55.) {
					vec3 routes=meadow_paths(w.xz);
					float aa=clamp(d*.0012,.28,2.25);
					vec4 bed=meadow_paint(w.xz,routes,vec3(noise*.57+.213,noise,textureLod(weathering,w.xz*.21+.7,1.3).r),d,aa);
					vec3 trail=w.x<0.?vec3(.633,.47,.339):vec3(.926,.798,.592);
					float walk=1.-smoothstep(-aa,.19+aa,min(routes.x,routes.y));
					al=mix(al,mix(bed.rgb,trail,walk),bed.a);
				}
			}
			if (w.z>980. && w.z<1121. && abs(w.x)<860.) {
				float ax=abs(w.x);
				float side=abs(mod(w.x+120.,240.)-120.);
				float row=abs(mod(w.z-990.4,28.)-14.);
				float xstreet=abs(w.z-clamp(w.z,1004.,1060.));
				float lane=min(side-4.5,max(max(xstreet-4.,row-4.),ax-716.));
				float rail=abs(w.z-1088.)-3.;
				float road=abs(w.z-1113.)-5.;
				vec3 original=al;
				float hamacho=1.-smoothstep(705.,726.,ax);
				float uv=smoothstep(1089.,1094.,w.z)*(1.-smoothstep(1106.,1108.,w.z));
				al=mix(al,mix(plate,vec3(.747,.783,.753),.735),hamacho*smoothstep(980.,994.,w.z)*(1.-smoothstep(1085.,1090.,w.z)));
				al=mix(al,mix(plate,vec3(.71,.813,.49),.873),uv);
				al=mix(al,vec3(.76,.75,.73),1.-smoothstep(-.6,1.5,min(lane,road)-1.45));
				al=mix(al,vec3(.459,.467,.49),1.-smoothstep(-.91,.91,min(lane,road)));
				al=mix(al,vec3(.66,.523,.457),1.-smoothstep(-1.,1.,rail));
				al=mix(al,original,smoothstep(726.,859.,ax));
			}
		} else if (UV.x<2.) {
			float seed=UV.y;
			vec3 glass=mix(vec3(.40,.60,.78),vec3(.48,.70,.87),seed)*(1.-.35*night);
			float horizon=smoothstep(8.,93.,w.y);
			vec3 masonry=mix(vec3(.80,.775,.745),vec3(.79,.82,.85),step(.27,seed));
			vec2 st=vec2(dot(w.xz,vec2(dir.z,-dir.x))/3.05+seed*13.,w.y/3.62+seed*.66);
			vec2 coverage=max(fwidth(st),vec2(.001));
			vec2 f=abs(fract(st)-.5);
			vec2 box=vec2(mix(.34,.49,step(.37,seed)),.309);
			vec2 m=1.-smoothstep(box-coverage*.52,box+coverage*.52,f);
			m=mix(m,2.*box,smoothstep(vec2(.68),vec2(1.09),coverage));
			float window=m.x*m.y;
			float light=step(.724,fract(dot(floor(st),vec2(.319,.491))+seed*7.7));
			light=mix(light,.276,smoothstep(.3,.76,coverage.y));
			glass+=vec3(.07,.08,.07)*horizon;
			al=mix(masonry,glass,window);
			al*=.88+.12*smoothstep(1.02,1.81,UV.x);
			al+=vec3(1.2,.81,.37)*light*window*night;
		} else if (UV.x>=4.) {
			// 真实浜町底模。用两路 UV 保存连续的楼色与材质，远处的窗格按足迹滤波。
			al=vec3((fract(UV)-.125)/.75,floor(UV.y)/31.);
			if(UV.x<5.) {
				vec2 st=vec2(dot(w.xz,vec2(dir.z,-dir.x))*.326,w.y/2.9);
				vec2 edge=abs(fract(st)-.5);
				vec2 span=clamp(fwidth(st)*.5,vec2(.02),vec2(.5));
				vec2 mask=1.-smoothstep(vec2(.215,.245)-span,vec2(.215,.245)+span,edge);
				mask=mix(mask,vec2(.43,.49),smoothstep(vec2(.262),vec2(.486),span));
				al=mix(al*.997,vec3(.46,.68,.84)*(1.-.45*night)+night*vec3(.49,.214,.095),mask.x*mask.y);
			} else {
				al=mix(al*1.104,vec3(.623,.677,.721),.146);
			}
		} else {
			float seed=UV.y;
			vec2 block=fract((w.xz+seed*18.)/12.);
			float mech=smoothstep(.18,.24,block.x)*(1.-smoothstep(.73,.82,block.x))
					*smoothstep(.38,.47,block.y)*(1.-smoothstep(.70,.81,block.y));
			al=mix(vec3(.72,.78,.82),vec3(.82,.80,.76),seed)+vec3(.05*mech);
			al=mix(al,plate,.23);
		}
	}
	float visible_from=field_on && street_start>0. ? min(street_start,cam_far*.928) : cam_far*.928;
	// 兼容档在几何裁剪前的重合区逐像素交接，兼顾俯视和沿海低空。
	float cover=0.;
	if (field_on && visible_from>=cam_far*.927 && d<cam_far*.982) {
		cover=.054*cam_far*fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711,.005836))));
	}
	if (d<visible_from+cover) { discard; }
	vec3 color=al*mix(c_shade,c_lit,lit);
	// 共用近景与远景的关卡雾，视距之外再轻轻收进天空色。
	float fog=.545*smoothstep(cam_far*.94,3000.,d);
	vec3 sky=mix(haze*vec3(.96,.99,1.),vec3(.096,.153,.255),night*.84);
	color=mix(color,sky,fog);
	ALBEDO=srgb_in?pow(max(color,vec3(0.)),vec3(2.2)):color;
	HB_CAP_GLOW
}
