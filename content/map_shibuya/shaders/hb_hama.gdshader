// 浜町 / 老海岸。楼面每个窗洞有独立的进深、内景和反射遮罩。
// 远近档共用门窗定位。分支内用分区前的梯度，避免隔壁招牌串色。
shader_type spatial;
render_mode depth_draw_opaque, cull_back;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define CEL_BAND
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"

uniform sampler2DArray hama : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray parlor : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D island_ink : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D meadow_ink : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float night=0.;
uniform float rain=0.;
uniform vec3 haze=vec3(.665,.84,.985);
varying vec3 scene;
varying vec3 tint;
varying flat float kind;
// 手机分两遍画：HB_SOLID 只画楼面、屋瓦和素面墙，HB_CUT 画其余几十种小件和要镂空的布帘、栏杆。
// 楼面占了大半个屏幕，不用再带着小件的代码，也没有 discard（带了它手机显卡写不了提前深度，被挡住的墙也得算一遍）。

void vertex() {
	kind=UV2.x;
#if defined(HB_SOLID) || defined(HB_CUT)
	bool wall=kind<300. || kind>=1000.;
#ifdef HB_SOLID
	if(!wall) {VERTEX=vec3(0.); kind=0.;}
#else
	if(wall) {VERTEX=vec3(0.); kind=0.;}
#endif
#endif
	highp float css=UV2.y;
	highp float r=floor(css/65536.);
	highp float g=floor((css-65536.*r)/256.);
	tint=vec3(r,g,css-65536.*r-256.*g)/255.;
	scene=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if(kind>=482. && kind<=489.) {
		// 骨架、牵线和纸面共用世界坐标风场，固定地桩。丝带在尾端再轻微摆动。
		float lift=clamp((VERTEX.y-21.)*.026,0.,1.);
		float t=TIME*.914+dot(VERTEX.xz,vec2(.047,.024))+VERTEX.y*.062;
		VERTEX.xyz+=vec3(.967*sin(t),1.127*cos(t*.764),2.093*sin(t*.749))*lift;
		if(kind==489.) {
			VERTEX.z+=.427*sin(TIME*3.307-UV.y*6.967+VERTEX.x*.239)*UV.y;
			VERTEX.y+=.274*cos(TIME*2.931-UV.y*8.16)*UV.y;
		}
		scene=VERTEX;
	}
	if(kind==478.) {
		float gust=TIME*2.32+VERTEX.z*1.37+VERTEX.x*.057-2.1*UV.y;
		VERTEX.xz+=UV.y*UV.y*(.139+.157*sin(gust)+.048*sin(gust*2.11))*vec2(.84,.67);
		VERTEX.y+=UV.y*UV.y*.068*cos(gust);
		scene=VERTEX;
	}
	if(kind>=460. && kind<476.) {
		// 离岛幟旗，横杆与旗杆两条固定边使用相同的 UV。
		float wave=2.08*TIME+.479*VERTEX.x+4.84*UV.y+1.086*UV.x;
		VERTEX.z+=UV.x*UV.y*(.218*sin(wave)+.079*sin(2.29*wave));
		VERTEX.x+=UV.x*UV.y*.074*cos(wave);
		scene=VERTEX;
	}
	if(kind==384.) {
		float taut=27.*UV.x*UV.y*max(0.,1.-UV.x-UV.y);
		VERTEX.y+=taut*.081*sin(.604*scene.x+.93*scene.z+TIME*1.83);
		scene.y=VERTEX.y;
	}
	if(kind==386.) {
		// 风铃下的短册仅在夹子以下弯动。
		float angle=sin(scene.x*2.08+TIME*2.171);
		float lean=.321+.237*angle+.206*sin(TIME*4.417+scene.z*1.98);
		VERTEX.z+=.348*UV.y*sin(lean);
		VERTEX.x+=.109*UV.y*cos(scene.x*.857+TIME*3.811);
		VERTEX.y+=.348*UV.y*(1.-cos(lean));
		scene=VERTEX;
	}
	if(kind>=374. && kind<376.) {
		// Longitudinal delay from the ring to the tail. The ring always stays on the line.
		float a=scene.x*.38+TIME*3.47-UV.x*7.;
		VERTEX.z+=UV.x*(.27*sin(a)+.122*sin(a*2.039));
		VERTEX.y+=UV.x*(.105*sin(TIME*2.381)+.126*sin(a+2.55));
		scene=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	}
	if((kind>=340. && kind<348.) || (kind>=350. && kind<366.)) {
		float a=scene.x*.23+scene.z*.616;
		VERTEX.x+=sin(TIME*2.4+a+UV.y*.6)*UV.y*.052;
		VERTEX.z+=cos(TIME*3.2+a+UV.x)*UV.y*.071;
	}
}
vec3 display(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c,vec3(.0)),vec3(2.2));
#endif
}
float inkline(float s,float band,float coverage) {
	float radius=clamp(coverage*.48,.001,.5);
	float q=abs(fract(s+.5)-.5);
	return clamp((band+radius-q)/(2.*radius),0.,min(1.,band/radius));
}
float sheet(vec2 q,vec2 d) {
	vec2 b=abs(q-.5)-.5;
	vec2 k=clamp(.5-b/max(d,vec2(1e-5)),vec2(0.),vec2(1.));
	return k.x*k.y;
}
vec4 tile(float page,vec2 q,vec2 scale,vec2 origin,vec2 dx,vec2 dy) {
	vec2 uv=origin+(clamp(q,vec2(.0),vec2(1.))*.979+.0105)*scale;
	return textureGrad(hama,vec3(uv,page),dx*scale,dy*scale);
}
vec4 signboard(float label,vec2 q,vec2 dx,vec2 dy,bool crest) {
	if(label>=128.) {
		float page=label-128.;
		vec2 size=crest ? vec2(.208,.208) : vec2(1.);
		vec2 at=crest ? vec2(.039,.082) : vec2(.0);
		vec2 base=vec2(0.,.25*mod(page,4.));
		return tile(8.+floor(page*.25),q,size*vec2(1.,.25)+vec2(0.,crest?.155:.0),base+at*vec2(1.,.25),dx,dy);
	}
	if(crest) {
		float k=mod(label,12.);
		vec2 origin=vec2(mod(k,2.),mod(floor(k*.5),2.))*.5;
		float letter=tile(8.+floor(k*.25),q,vec2(.5),origin,dx,dy).a;
		vec3 print_col=dot(tint,vec3(.299,.587,.114))>.684 ? vec3(.099,.182,.257) : vec3(.996,.941,.776);
		return vec4(mix(tint*.902,print_col,letter),1.);
	}
	vec2 base=vec2(mod(label,2.)*.5,floor(mod(label,16.)*.5)*.125);
	vec2 size=vec2(.493,.117);
	vec2 at=base+vec2(.0035,.004)+q*size;
	return textureGrad(parlor,vec3(at,16.+floor(label/16.)),dx*size,dy*size);
}
// Match each local sign with the counter behind the glass. 16+ means
// one of eight Hama interiors, two deep per page.
int room_id(int theme) {
	if(theme<128) {return theme%12;}
	if(theme==128 || theme==135) {return 16;}
	if(theme==129 || theme==136) {return 17;}
	if(theme==130) {return 1;}
	if(theme==131) {return 18;}
	if(theme==132) {return 19;}
	if(theme==133) {return 6;}
	if(theme==134) {return 0;}
	if(theme==137) {return 3;}
	if(theme==138) {return 2;}
	if(theme==139) {return 20;}
	if(theme==140) {return 7;}
	if(theme==142) {return 21;}
	if(theme==143) {return 22;}
	return 23;
}
vec4 counter(int room,vec2 at,vec2 dx,vec2 dy) {
	if(room<16) {return textureGrad(parlor,vec3(at,float(room)),dx,dy);}
	float k=float(room-16);
	return tile(16.+floor(k*.5),at,vec2(1.,.5),vec2(.0,mod(k,2.)*.5),dx,dy);
}
vec3 window_view(vec3 n,vec3 ray,float seed) {
	vec3 d=reflect(ray,n);
	float u=d.x+d.z;
	float x=(u+.47*seed)*6.;
	float line=fract(floor(x)*.397+.37*seed);
	float value=smoothstep(-.015,.024,d.y-.259*line+.011*scene.y);
	// SCN-12：窗里照出来的是浅蓝的街和蓝天，不再是深灰。夜里仍压到原来的亮度。
	vec3 c=mix(vec3(.42,.58,.74),vec3(.53,.69,.85),line);
	vec3 cloud=mix(haze,vec3(.30,.60,.90),clamp(d.y,0.,1.));
	return mix(c,cloud,value)*(.974-.86*night);
}

void fragment() {
	vec3 c=tint;
	float dist=length(VERTEX);
	vec3 ray=normalize(scene-CAMERA_POSITION_WORLD);
	vec3 facing=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	HbFace material=hb_face(scene,NORMAL,mat3(INV_VIEW_MATRIX),dist);
	vec3 glow=vec3(0.);
	float glass=0.;
	float metal=.0;
	vec2 dx=dFdx(UV);
	vec2 dy=dFdy(UV);
	vec2 dd=abs(dx)+abs(dy);
	int id=int(kind+.5);
#ifndef HB_SOLID
	if(id>=482 && id<=486) {
		// 浜风祭的五张纸鸢。花纹按整幅 UV 拼接，背面沿用宣纸透色。
		vec2 q=UV*2.-1.;
		float aa=clamp(.93*(dd.x+dd.y),.002,.17);
		vec3 navy=vec3(.055,.193,.371);
		vec3 milk=vec3(1.,.934,.774);
		vec3 gold=vec3(1.,.679,.213);
		float hem=max(abs(q.x),abs(q.y));
		float ring=length(q-vec2(0.,-.214));
		if(id==482) {
			// 夕日、白鹤、青海波。
			c=mix(c,gold,1.-smoothstep(.627-aa,.627+aa,ring));
			float arch=-.043-.75*abs(q.x)+.686*q.x*q.x;
			float wing=abs(q.y-arch)-.173*(1.-smoothstep(.06,.79,abs(q.x)));
			float neck=length((q-vec2(.04,-.221))*vec2(1.04,.23))-.056;
			float bird=1.-smoothstep(-aa,aa,min(wing,min(neck,length(q-vec2(.08,-.44))-.084)));
			c=mix(c,milk,bird);
			float water=sin(7.6*q.x)*.094;
			float waves=length(vec2(fract(q.x*1.879)-.5,q.y*1.634-1.024));
			vec3 foam=mix(navy,vec3(.151,.63,.729),smoothstep(.072,.376,q.y));
			foam=mix(foam,milk,(1.-smoothstep(.033,.033+aa,abs(fract(waves*4.)-.5)))*.76);
			c=mix(c,foam,smoothstep(.359-aa,.359+aa,q.y+water));
		}else if(id==483) {
			float peak=q.y+.393-.92*abs(q.x);
			float snow=-.103+.071*cos(q.x*14.)+.094*sin(q.x*17.);
			c=mix(c,vec3(.961,.308,.179),1.-smoothstep(.286-aa,.286+aa,length(q-vec2(.46,-.442))));
			c=mix(c,mix(milk,navy,smoothstep(snow-aa,snow+aa,q.y)),smoothstep(-aa,aa,peak));
			float stripe=abs(fract((q.y+sin(q.x*4.)*.092)*5.)-.5);
			c=mix(c,milk,.826*smoothstep(.477,.548,q.y)*(1.-smoothstep(.09,.09+aa,stripe)));
		}else if(id==484) {
			c=mix(c,navy,step(0.,q.x*q.y));
			c=mix(c,gold,1.-smoothstep(.086,.086+aa,abs(q.x*q.y)));
			c=mix(c,milk,1.-smoothstep(.263,.263+aa,length(q)));
		}else if(id==485) {
			float eye=length(vec2(abs(q.x)-.499,q.y+.546));
			float scale=length(vec2(fract(q.x*1.5)-.5,fract(q.y*3.)-.49));
			c=mix(c,milk,.67*step(-.182,q.y)*(1.-smoothstep(.046,.046+aa,abs(scale-.375))));
			c=mix(c,milk,1.-smoothstep(.184,.184+aa,eye));
			c=mix(c,navy,1.-smoothstep(.106,.106+aa,eye));
		}else{
			float star=cos(12.*atan(q.y-.18,q.x+.0001));
			c=mix(c,gold,smoothstep(-.027-aa,.027+aa,star));
			c=mix(c,milk,1.-smoothstep(.39,.39+aa,length(q-vec2(0.,.18))));
		}
		c=mix(c,milk,smoothstep(.854,.884,hem));
		c=mix(c,navy,smoothstep(.928,.946,hem));
		hb_dress(material,c,47,1.758,.012,.713);
		glow=c*(.213+night*.31);
	}else if(id>=487 && id<=489) {
		hb_dress(material,c,id==487?33:47,.872,.012,.692);
		if(id==489) {
			c*=.914+.108*sin(scene.y*3.24+TIME);
			glow=c*(.114+night*.323);
		}
	}else if(id==490 || id==492 || id==494) {
		float trim=min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y));
		float nn=id==490?14.:7.;
		vec2 weave=fract(UV*nn);
		vec2 grain=step(vec2(.539),weave);
		float stripe=(grain.x+grain.y)*.345;
		if(id==492) {
			stripe=.573*step(.481,fract(UV.x*6.));
			stripe+=.108*sin(UV.y*PI);
		}
		c=mix(c,vec3(.989,.931,.776),max(stripe,1.-smoothstep(.022,.035,trim)));
		c*=.98-.271*(1.-smoothstep(.003,.009+dd.x,abs(trim-.066)));
		hb_dress(material,c,47,.658,.057,.738);
		glow=c*(.064+night*.185);
	}else if(id==491){
		float strand=.5+.5*sin(UV.y*53.+.76*sin(UV.x*91.));
		c*=.663+.464*strand;
		hb_dress(material,c,33,.34,.057,.715);
	}else if(id==480 || id==481) {
		// 花园入口。两张印刷画与花簇共用一页，收边防止跨格采到透明像素。
		vec2 span=vec2(504.,120.)/1024.;
		vec2 origin=vec2(516.,id==480?772.:900.)/1024.;
		c=textureGrad(meadow_ink,origin+UV*span,dx*span,dy*span).rgb;
		glow=c*(.114+night*1.32);
	} else if(id==479) {
		float ribs=.5+.5*cos(scene.y*262.);
		c*=1.-.153*pow(ribs,4.)*(1.-smoothstep(3.,14.,dist));
		glow=c*vec3(1.,.816,.525)*(.147+2.716*night);
	} else if(id==478) {
		float hem=1.-smoothstep(.021,.033+dd.y,abs(UV.y-.108));
		float disc=length((UV-vec2(.5,.344))*vec2(1.,1.12));
		float mon=1.-smoothstep(.017,.026+dd.x,abs(disc-.128));
		c=mix(c,tint.b>tint.r?vec3(1.,.959,.673):vec3(.987,.676,.289),max(hem,mon));
		c*=.82+.224*UV.y+.059*sin(UV.x*10.);
		glow=c*(.111+night*.335);
	} else if(id==477) {
		float rib=1.-smoothstep(.016,.041+dd.x,min(UV.x,1.-UV.x));
		float grain=sin(dot(scene,vec3(40.41,1.74,26.476)))*cos(dot(scene,vec3(13.722,4.87,57.99)));
		c*=.965+.057*grain*(1.-smoothstep(4.,16.,dist))-.28*rib+.092*sin(UV.x*PI);
		glow=c*(.078+night*.33);
	} else
#endif
#ifndef HB_CUT
	if(id>=1000) {
		int outer=id-1000;
		int side=outer/16384;
		int theme=(outer-side*16384)/64;
		int finish=outer-side*16384-theme*64;
		float k=float(theme);
		float y=UV.y;
		float x=UV.x;
		float first=step(y,3.192);
		float level=floor(max(.0,y-.35)/2.9);
		float story=y-level*2.9;
		float seed=fract(.389*k+.347*level+.186*float(side));
		float tinting=finish==34?.31:.18;
		hb_dress(material,c,finish,hb_course(finish),tinting,1.);
		if(y<.37) {
			int base=finish==34 ? 15 : 61;
			c=mix(vec3(.70,.69,.67),vec3(.80,.80,.785),seed);
			hb_dress(material,c,base,2.31,.54,.85);
			c*=.82+.16*smoothstep(-.664,.411,y);
			c*=.88+.12*smoothstep(.0,.086,.37-y);
		} else {
			float entry=(side==0 || side==3) ? 1. : .0;
			float top=1.-smoothstep(.0,.73,3.25-story);
			float contact=smoothstep(.0,.39,y-.36);
			float shadow=inkline((y-.32)/2.9,.019,dd.y/2.9);
			float corner=smoothstep(.006,.031,min(x,1.-x));
			c*=.96+.04*corner;
			c*=.92+.08*contact;
			c*=1.-shadow*.12-top*.08;
			// Wainscot, timber or ceramic. Each family shares one palette.
			if(story<1.04 && level<.5 && (finish==34 || mod(k,4.)<1.)) {
				vec3 base=c*vec3(.84,.79,.74);
				hb_dress(material,base,finish==34?32:14,2.1,.41,1.);
				c=mix(base,c,smoothstep(.96,1.04,story));
			}
			if(first>.5 && side==3) {
				vec2 scale=vec2(1./.891,-1./2.366);
				vec2 q=(UV-vec2(.0545,2.607))*scale;
				float opening=sheet(q,dd*abs(scale));
				vec2 at=clamp(q,vec2(.0),vec2(1.));
				int catalog=room_id(theme);
				vec4 front=counter(catalog,at,dx*scale,dy*scale);
				float aperture=smoothstep(.43,.79,front.a);
				if(aperture>.03 && dist<51.) {
					vec2 off=vec2(dot(ray,vec3(facing.z,0.,-facing.x)),-ray.y)/max(.54,-dot(ray,facing));
					vec2 inside=clamp(at+off*vec2(.017,.041),vec2(.02),vec2(.98));
					vec4 shelf=counter(catalog,inside,dx*scale,dy*scale);
					float strength=aperture*smoothstep(.55,.85,shelf.a)*(1.-smoothstep(21.,51.,dist));
					front.rgb=mix(front.rgb,shelf.rgb,strength);
				}
				c=mix(c,front.rgb,opening);
				glass=opening*aperture*.43;
				glow=c*(.147+.94*night)*opening*(.46+.54*front.a);
			} else {
				bool single=first>.5 && side==0;
				bool door=single && x<.422;
				float left=step(.5,x);
				float center=single?(door?.24:.687):(.25+left*.50);
				float wide=door?.139:(single?.261:(side==2?.192:.233));
				float bottom=door?.34:(single?1.086:1.182);
				float tall=door?2.218:(single?1.395:1.362);
				vec2 span=vec2(1./wide,-1./tall);
				vec2 term=(vec2(x,story)-vec2(center,bottom+tall))*span+vec2(.5,.0);
				float panel=sheet(term,dd*abs(span));
				float inset=sheet((term-vec2(.5,.074))*vec2(.932,.922)+vec2(.5,.0),dd*abs(span));
				c*=1.-.228*inset;
				if(panel>.002) {
					float variant=mod(k+left*5.+level*3.+float(side),8.);
					vec4 pane;
					if(door) {
						variant=mod(k,6.);
						pane=tile(4.+floor(variant*.5),term,vec2(.5,1.),vec2(.5*mod(variant,2.),0.),dx*span,dy*span);
					} else {
						pane=tile(floor(variant*.5),term,vec2(1.,.5),vec2(0.,.5*mod(variant,2.)),dx*span,dy*span);
					}
					float shade=1.-.22*(1.-smoothstep(.0,.105,term.y));
					c=mix(c,pane.rgb*shade,panel);
					glass=pane.a*panel;
					float burning=smoothstep(.378,.546,fract(seed+.229*left+.692*variant));
					glow=vec3(.986,.735,.407)*glass*burning*night;
					glow+=c*vec3(.136,.19,.224)*glass;
				}
			}
		}
	} else
#endif
#ifndef HB_SOLID
	if(id>=830) {
		vec2 q=vec2(UV.y,1.-UV.x);
		vec4 flag=signboard(kind-830.,q,vec2(dx.y,-dx.x),vec2(dy.y,-dy.x),false);
		c=flag.rgb;
		glow=c*(.134+.318*night);
	} else if(id>=500) {
		bool crest=id>=690;
		vec4 face=signboard(kind-(crest?690.:500.),UV,dx,dy,crest);
		float rim=min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y)*.41);
		c=mix(vec3(.19,.22,.251),face.rgb,smoothstep(.0,.016,rim));
		glow=c*(.373+.793*night);
	} else if(id>=400 && id<416) {
		// The merchandise in each half of the window sits either side of a door.
		vec2 scale=vec2(.338,.491);
		vec2 at=vec2(.034+.594*mod(kind,2.),.227)+UV*scale;
		vec4 booth=counter(16+(id-400)/2,at,dx*scale,dy*scale);
		c=booth.rgb;
		glass=.32*booth.a;
		glow=c*(.072+.711*night);
	} else if((id>=430 && id<446) || (id>=460 && id<476)) {
		int cell=id>=460?id-460:id-430;
		vec2 origin=vec2(float(cell%4),float(cell/4));
		vec2 at=(origin+clamp(UV,vec2(.012),vec2(.988)))*.25;
		float mark=textureGrad(island_ink,at,dx*.25,dy*.25).b;
		vec3 paper=c;
		float warm=step(.731,paper.r)*step(.53,paper.g);
		vec3 dye=mix(cell==0||cell==1?vec3(.98,.784,.38):vec3(.978,.956,.846),
				vec3(.426,.109,.072),warm);
		float white=1.-smoothstep(.048,.383,max(dd.x,dd.y));
		c=mix(c,dye,mark*white);
		c*=.94+.076*UV.y;
		glow=paper*warm*(1.-mark)*(.22+night*1.47);
		glow+=dye*night*.296*mark*(1.-warm);
		material.grit=.416;
	} else if(id==416) {
		// A slotted Fresnel lens, seen through the lantern room glazing.
		float sweep=max(0.,dot(facing.xz,vec2(cos(.731*TIME),sin(.731*TIME))));
		float band=1.-smoothstep(.21,.348,abs(UV.y-.502));
		float etch=inkline(UV.y*17.,.112,dd.y*17.);
		float core=band*(.147+.853*pow(sweep,23.));
		float trim=inkline(UV.y*3.,.052,dd.y*3.);
		c=mix(vec3(.216,.354,.491),vec3(.952,.821,.461),core);
		c=mix(c,vec3(.143,.186,.25),.8*trim);
		glass=.744*(1.-core);
		glow=vec3(1.,.783,.393)*(.236+night*1.95)*(.163+core*1.66)*(1.-.28*etch);
	} else if(id==417) {
		vec2 side=min(UV,1.-UV);
		float edge=min(side.x,side.y*1.77);
		float clean=smoothstep(.064,.079,edge);
		float pane=(1.-inkline(UV.y*3.,.05,dd.y*3.))*(1.-inkline(UV.x*2.,.04,dd.x*2.))*clean;
		c=mix(c,vec3(.34,.56,.74)*(.82+.2*(1.-UV.y)),pane);
		glass=pane*.89;
		metal=.65*(1.-pane);
		glow=vec3(.943,.623,.317)*pane*.98*night;
	} else if(id==418) {
		float weave=UV.x*4.7+UV.y*1.656;
		c*=.886+.096*sin(6.283*weave)+.134*inkline(weave,.215,dot(dd,vec2(4.7,1.656)));
		hb_dress(material,c,11,.813,.135,.617);
	} else if(id==419) {
		hb_dress(material,c,30,1.44,.24,.892);
		vec2 course=vec2(dot(scene.xz,vec2(.307,.938)),scene.y/.176);
		float joint=inkline(course.x*1.473+floor(course.y)*.5,.017,
				abs(dFdx(course.x))+abs(dFdy(course.x)));
		c*=.97-.116*joint;
		material.grit=.735;
	} else if(id==384) {
		// 三角帆的锁边、拼布和弧形浪纹。颜色按各片海堤的朝向交错。
		float rim=min(1.-UV.x-UV.y,min(UV.x,UV.y));
		float dr=max(.00032,fwidth(rim));
		float edge=1.-smoothstep(.016-dr,.016+dr,rim);
		float seam=(1.-smoothstep(.001,.0018+dr,abs(rim-.022)))*(1.-smoothstep(.003,.013,dr));
		float broad=UV.x+.144*sin(UV.y*6.687)+.024*sin(UV.y*21.);
		float wave=inkline(broad*5.3,.16,min(.8,fwidth(broad)*5.3));
		float tip=1.-smoothstep(.34,.37,broad);
		float cut=1.-smoothstep(.123,.126+dd.x,length(UV-vec2(.545,.209)));
		vec3 linen=vec3(.99,.934,.789);
		vec3 dye=mix(linen,vec3(.169,.471,.602),smoothstep(.75,.867,c.g));
		c=mix(c,dye,.32*tip+.586*wave*tip);
		c=mix(c,vec3(1.,.741,.231),cut*.954);
		c=mix(c,dye,edge*.93+seam*.47);
		hb_dress(material,c,47,1.83,.185,.64);
		glow=c*(.163+.19*night);
	} else if(id==385) {
		float fres=1.-abs(dot(facing,ray));
		float fang=smoothstep(.771,.935,abs(facing.z+facing.y*.36));
		c=mix(c,vec3(.874,.969,1.),.37+.53*fres);
		c+=fang*.21;
		glass=.423;
		glow=c*(.21+.61*night);
	} else if(id==386) {
		float stripe=inkline(UV.y*5.,.077,dd.y*5.);
		c=mix(c,vec3(1.,.967,.863),stripe*.753);
		glow=c*(.108+.31*night);
	} else if(id==376) {
		float flux=max(.0,dot(facing.xz,vec2(cos(TIME*.734),sin(TIME*.734))));
		float lamps=.277+pow(flux,8.)*.979;
		glass=.397;
		c=mix(tint,vec3(1.,.917,.716),lamps*.76);
		glow=vec3(1.,.733,.357)*lamps*(.67+1.92*night);
	} else if(id==374 || id==375) {
		vec4 silk=tile(23.,UV,vec2(1.,.5),vec2(.0,(kind-374.)*.5),dx,dy);
		c=silk.rgb;
		hb_dress(material,c,47,1.475,.021,.467);
		glow=c*(.135+.163*night);
	} else if(id>=370 && id<374) {
		float k=kind-370.;
		vec4 print_plate=tile(22.,UV,vec2(.5),vec2(mod(k,2.),floor(k*.5))*.5,dx,dy);
		c=print_plate.rgb;
		glow=c*(.124+.611*night);
	} else if(id>=350 && id<366) {
		float k=kind-350.;
		float page=k>=8.?20.+floor((k-8.)*.25):12.+floor(k*.25);
		vec4 pic=tile(page,UV,vec2(.25,1.),vec2(.25*mod(k,4.),.0),dx,dy);
		c=pic.rgb*(.94+.063*cos(UV.x*22.));
		glow=c*(.153+.387*night);
		hb_dress(material,c,47,1.2,.01,.59);
	} else if(id>=340 && id<344) {
		vec4 cloth=tile(15.,UV,vec2(.25,1.),vec2(.25*(kind-340.),0.),dx,dy);
		if(cloth.a<.42) {discard;}
		c=cloth.rgb;
		hb_dress(material,c,47,.736,.017,.75);
	} else if(id>=330 && id<334) {
		vec4 leaves=tile(14.,UV,vec2(1.,.25),vec2(0.,.25*(kind-330.)),dx,dy);
		if(leaves.a<.385) {discard;}
		c=leaves.rgb;
		glow=c*.127;
	} else if(id>=323 && id<329) {
		vec2 origin=vec2(mod(kind-323.,3.)*172.,341.+floor((kind-323.)/3.)*86.)/512.;
		c=tile(7.,UV,vec2(166.,79.)/512.,origin,dx,dy).rgb;
		glow=c*.203;
	} else if(id==321) {
		// Cast metal flap, a narrow recess, nameplate and keyhole.
		float slot=1.-smoothstep(.052,.061,abs(UV.y-.236));
		float edge=1.-smoothstep(.071,.095,abs(UV.y-.236));
		float label=step(abs(UV.x-.38),.282)*step(abs(UV.y-.602),.126);
		float key=1.-smoothstep(.067,.083,length(UV-vec2(.816,.61)));
		c=mix(vec3(.26,.209,.186),vec3(.599,.538,.437),edge+key);
		c=mix(c,vec3(.1,.093,.104),slot);
		c=mix(c,vec3(.857,.776,.696),label);
		c*=1.-.46*step(abs(UV.y-.60),.058)*inkline(UV.x*9.,.203,dd.x*9.)*label;
		metal=.46;
	} else if(id==320) {
		hb_dress(material,c,56,1.067,.31,.946);
	} else if(id==319) {
		c*=.86+.34*smoothstep(.15,.275,UV.y)-.296*smoothstep(.72,.83,UV.y);
		hb_dress(material,c,38,2.64,.094,.628);
	} else if(id==316 || id==318) {
		float stripe=inkline(UV.x*7.,.24,dd.x*7.);
		c=mix(c,vec3(.927,.879,.749),stripe*.91);
		hb_dress(material,c,47,1.4,.052,.79);
		glow=c*(.078+.231*night);
	} else if(id==314) {
		vec2 p=UV*vec2(7.,5.);
		vec2 w=dd*vec2(7.,5.);
		float bar=max(inkline(p.x,.021,w.x),inkline(p.y,.023,w.y));
		float light=inkline(p.x*5.,.023,w.x*5.);
		c=mix(c,vec3(.16,.33,.52),.77);
		c+=vec3(.104,.131,.17)*UV.x+.072*light;
		c=mix(c,vec3(.588,.672,.745),bar);
		glass=.354;
		metal=.3;
	} else if(id==312 || id==313 || id==317 || id==309) {
		float count=id==313?22.:(id==317?31.:13.);
		float direction=id==309?UV.y:UV.x;
		float span=id==309?dd.y:dd.x;
		float bar=inkline(direction*count,.092,span*count);
		float rails=max(bar,step(min(UV.y,1.-UV.y),.104));
		if(id==313 && rails<.315) {discard;}
		if(id==312 || id==313) {
			c=mix(vec3(.209,.263,.284),c,rails);
			metal=.61;
		} else {
			c*=.651+.295*bar+.166*fract(direction*count);
		}
	} else if(id==311) {
		float rail=inkline(UV.x*7.,.036,dd.x*7.);
		c*=1.-rail*.64;
		glass=.743*(1.-rail);
	} else if(id==310) {
		vec2 lip=min(UV,1.-UV);
		float lamp=smoothstep(.069,.103,lip.x)*smoothstep(.087,.12,lip.y);
		lamp*=1.-.92*inkline(UV.y*3.,.035,dd.y*3.);
		vec3 rice=c*(.91+.166*sin(UV.x*PI));
		c=mix(vec3(.258,.199,.159),rice,lamp);
		metal=.6*(1.-lamp);
		glow=rice*lamp*(.217+night*1.237);
	} else if(id==308) {
		glow=c*(.27+night*1.239);
	} else if(id==306) {
		c=tile(7.,UV,vec2(1.,.65),vec2(0.),dx,dy).rgb;
	} else if(id==305) {
		c*=.794+.184*UV.y;
		hb_dress(material,c,11,3.,.084,.644);
	} else
#endif
	if(id>=36 && id<=39) {
		float course=material.at.y*3.38;
		float f=3.38*(abs(material.dx.y)+abs(material.dy.y));
		float ridge=inkline(course,.073,f);
		float recess=inkline(course-.192,.052,f);
		// SCN-12：瓦面按本色提亮，深瓦也有颜色；起伏收小，近看不再皱成一片。
		float value=dot(c,vec3(.30,.59,.11));
		c=min(c*(.36+.52*value)/max(value,.08),vec3(.86));
		hb_dress(material,c,id,3.253,.10,.48);
		material.bump*=.40;
		c*=1.+.07*ridge-.12*recess;
		metal=id>=38?.12:.03;
	} else {
		int cover=(id>0 && id<64)?id:hb_enamel(c);
		hb_dress(material,c,cover,hb_course(cover),.12,.847);
	}
	if(glass>.005) {
		vec3 reflection=window_view(facing,ray,fract(kind*.673));
		float edge=pow(clamp(1.+dot(facing,ray),0.,1.),2.);
		float amount=glass*min(.90,.58+.30*edge);
		c=mix(c,reflection,amount);
		glow+=reflection*amount*.25;
	}
	ALBEDO=display(clamp(c,vec3(.001),vec3(1.)));
	EMISSION=display(max(glow,vec3(0.)));
	NORMAL=hb_polish(NORMAL,material);
	ROUGHNESS=max(.139,mix(material.grit,.194,glass)*(1.-.248*rain*glass));      // SCN-13：雨天只有玻璃更亮
	METALLIC=.227*max(metal,material.alloy);
	SPECULAR=.054+.28*glass;
	HB_CAP
}
