// Urban traffic. The printed sheet is used only by the 12 local environment meshes.
// Plate number and wrap are chosen before interpolation. No screen copy or environment probe.
uniform sampler2D motor : filter_linear_mipmap_anisotropic, repeat_disable;

vec2 motor_uv(vec2 st,float layer,float id) {
	int tile=int(layer+.5);
	float model=mod(id,4.);
	vec2 block=vec2(mod(model,2.),floor(model*.5));
	vec4 zone=vec4(768.,896.,256.,128.);
	if(tile==0) {zone=vec4(block*vec2(512.,176.),512.,176.);}
	else if(tile==1) {zone=vec4(block*vec2(512.,80.)+vec2(0.,352.),512.,80.);}
	else if(tile==2) {zone=vec4(block*vec2(256.,64.)+vec2(512.,640.),256.,64.);}
	else if(tile==3) {zone=vec4(0.,640.,384.,64.);}
	else if(tile==4) {zone=vec4(0.,704.,224.,64.);}
	else if(tile==5) {zone=vec4(224.,704.,160.,64.);}
	else if(tile==6) {zone=vec4(384.,640.,128.,128.);}
	else if(tile<10) {
		float number=tile==7?mod(id,8.):(tile==8 ? 8. : 12.)+model;
		zone=vec4(mod(number,8.)*128.,768.+64.*floor(number*.125),128.,64.);
	} else if(tile==10){zone=vec4(0.,896.,256.,128.);}
	else if(tile==11){zone=vec4(256.,896.,128.,128.);}
	else if(tile==12){zone=vec4(384.,896.,128.,128.);}
	else if(tile==13){zone=vec4(512.,896.,256.,128.);}
	else if(tile>=15) {
		float lamp=layer-15.;
		zone=vec4(mod(lamp,4.)*256.,512.+floor(lamp*.25)*64.,256.,64.);
	}
	return (zone.xy+vec2(1.62)+st*(zone.zw-3.24))*(1./1024.);
}

// Put the brake caliper behind the spokes. The rotation is in local wheel space,
// with the tyre, ground contact and chrome reflection fixed in their own spaces.
vec3 motor_wheel(vec2 p,vec2 turn,float spokes,float pixel) {
	float r=length(p);
	vec2 v=vec2(dot(turn,p),dot(vec2(-turn.y,turn.x),p));
	float t=clamp(v.x/max(.002,r),-1.,1.);
	float t2=2.*t*t-1.;
	float t3=t*(2.*t2-1.);
	float t4=2.*t2*t2-1.;
	float phase=spokes<4.5?t4:(spokes<5.5?(2.*t*t4-t3):(spokes<7.?2.*t3*t3-1.:2.*t4*t4-1.));
	float twin=1.-smoothstep(.24,.27,abs(phase-.678));
	float aa=clamp(pixel,.005,.105);
	float detail=1.-smoothstep(.056,.171,pixel);
	float taper=smoothstep(.19,.325,r);
	float ray=smoothstep(.179+.467*taper,.49+.38*taper,phase);
	if(spokes>7.9 || spokes<4.5){ray=max(ray*.84,twin*taper);}
	float edge=smoothstep(.57-aa,.59+aa,r);
	float bright=max(ray,max(edge,1.-smoothstep(.152,.192,r)));
	float lug=smoothstep(.922,.994,phase)*(1.-smoothstep(.018,.035,abs(r-.121)));
	vec3 ingot=mix(vec3(.283,.349,.465),vec3(.893,.932,.992),smoothstep(-.5,.44,p.x));
	ingot*=.779+.265*smoothstep(.72,.936,phase);
	vec3 rotor=vec3(.063,.096,.156);
	float rotor_r=smoothstep(.211,.29,r)*(1.-smoothstep(.416,.523,r));
	rotor+=vec3(.24,.25,.264)*rotor_r;
	float caliper=(1.-smoothstep(.063,.112,abs(p.y-.354)))*(1.-smoothstep(.145,.241,abs(p.x)));
	rotor=mix(rotor,vec3(.798,.132,.125),caliper*rotor_r);
	vec3 steel=mix(rotor,ingot,bright);
	steel=mix(steel,vec3(.075,.127,.192),lug+.446*(1.-smoothstep(.061,.072,r)));
	steel=mix(steel,vec3(.78,.852,.897),1.-smoothstep(.012,.041,abs(r-.593)));
	vec3 tyre=vec3(.082,.098,.145)+vec3(.049,.056,.063)*(1.-smoothstep(.752,.937,r));
	tyre+=.062*(1.-smoothstep(.009,.028,abs(r-.806)));
	steel=mix(.614*ingot+vec3(.073,.089,.105),steel,detail);
	return mix(steel,tyre,smoothstep(.683-aa,.697+aa,r));
}

float drive_seat(vec2 p,vec2 box,float radius,float px) {
	vec2 v=abs(p)-box+radius;
	float d=length(max(v,vec2(0.)))+min(max(v.x,v.y),.0)-radius;
	return 1.-smoothstep(-px,px,d);
}

// View-dependent cabin. The inner plane shifts independently from the seal and
// sky reflection. A bus has overhead rails, high benches and hanging handles.
vec3 motor_cabin(float type,vec2 uv,vec3 eye,vec3 reflected,float night,float px,float range_m,float live) {
	bool side=type>1.5&&type<4.5;
	bool transit=abs(type-4.)<.45;
	bool front=abs(type-5.)<.5||type<.5||type>6.5;
	bool van=type>4.5&&type<7.5;
	float aa=clamp(px*.71,.004,.071);
	float closeup=1.-smoothstep(23.,49.,range_m);
	float edge=1.-drive_seat(uv-.5,vec2(side?.477:.456,.444),.028,aa);
	vec3 inside=mix(vec3(.161,.26,.366),vec3(.054,.084,.123),uv.y);
	vec3 trim=vec3(.048,.072,.104);
	float tint=smoothstep(.151,.207,uv.y);
	if(closeup>.0) {
		vec2 shift=vec2(side?eye.z:eye.x,-eye.y);
		vec2 q=uv-shift*(side?vec2(.214,.316):vec2(.17,.463));
		vec3 inner=mix(vec3(.384,.559,.617),vec3(.129,.225,.303),smoothstep(.224,.708,q.y));
		float halo=1.-smoothstep(.17,.519,abs(q.x-.5));
		inner*=.713+.271*halo;
		inner*=mix(vec3(1.),vec3(.427,.511,.664),night);
		if(transit){
			float slat=1.-smoothstep(.012,.025+aa,abs(q.y-.17));
			vec2 p=vec2(abs(q.x-.5)-.219,q.y-.359);
			float handle=1.-smoothstep(.012,.021+aa,abs(length(p)-.068));
			handle=max(handle,(1.-smoothstep(.006,.013+aa,abs(p.x)))*step(.168,q.y)*step(q.y,.296));
			inner+=vec3(.493,.372,.228)*night*(1.-smoothstep(.467,.872,q.y));
			inner=mix(inner,vec3(.149,.173,.209),max(slat,handle));
			float back=drive_seat(vec2(abs(q.x-.5)-.234,q.y-.96),vec2(.196,.247),.067,aa);
			inner=mix(inner,vec3(.077,.166,.211),back);
		} else {
			vec2 p=q-.5;
			float split=side?.022:(van?.305:.24);
			float y=van?.67:.546;
			float seat=drive_seat(vec2(abs(p.x)-split,q.y-y-.268),vec2(side?.226:.162,.261),.091,aa);
			float rest=drive_seat(vec2(abs(p.x)-split,q.y-y+.08),vec2(side?.15:.086,.129),.054,aa);
			float belt=1.-smoothstep(.017,.036+aa,abs(abs(p.x)-.45+.148*p.y));
			inner=mix(inner,trim*.949,max(belt,max(seat,rest)));
			if(live>.5 && (front||abs(type-3.)<.35)){
				vec2 face=q-vec2(side?.508:.258,y-.135);
				float hair=drive_seat(face,vec2(side?.129:.086,.172),.078,aa);
				float collar=drive_seat(face-vec2(.0,.245),vec2(.151,.149),.118,aa);
				inner=mix(inner,trim*.853,max(hair,collar));
			}
			if(front){
				vec2 wheel=(q-vec2(.259,.806))*vec2(1.,.61);
				float rim=1.-smoothstep(.009,.014+aa,abs(length(wheel)-.117));
				float visor=drive_seat(uv-vec2(.5,.176),vec2(.072,.034),.011,aa);
				inner=mix(inner,trim,max(rim,visor));
				inner=mix(inner,vec3(.045,.067,.119),smoothstep(.806,.848,q.y));
			}
		}
		inside=mix(inside,inner,closeup*.9);
	}
	float sheen=uv.x*.244-uv.y+reflected.y*.24;
	float streak=smoothstep(-.399,-.35,sheen)*(1.-smoothstep(-.318,-.296,sheen));
	inside*=mix(vec3(.433,.556,.693),vec3(1.),tint);
	inside+=vec3(.128,.156,.181)*streak*(1.-night*.66);
	return mix(inside,trim,edge);
}
