shader_type spatial;
render_mode depth_draw_opaque,cull_back,specular_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define CEL_BAND
#include "res://shaders/cel/cel_light.gdshaderinc"

// City signal housing and emissive lenses share a single instance transform, and
// therefore also fall and reset as one prop. state is cl_cars' four traffic phases.
uniform vec4 state=vec4(0.,2.,0.,2.);
varying vec3 local_p;
varying vec3 local_n;
varying vec3 paint;
varying flat vec2 phase;
varying flat float overpass;
void vertex(){
	local_p=VERTEX;
	local_n=NORMAL;
	paint=COLOR.rgb;
	// The boulevard carries only circular lamp lenses on a horizontal gantry.
	// Their baked centres use a 59 cm pitch and face along the instance Z axis.
	bool gantry=UV2.x<-.5 && VERTEX.x>4.;
	overpass=gantry?1.:0.;
	if(gantry) {
		local_p=vec3((VERTEX.x-5.85)*(.4/.59),5.9+(VERTEX.y-5.09)*.68,3.462);
		local_n=vec3(0.,0.,1.);
	}
	// All pole yaws are corner bisectors. Cabinets look down the street.
	vec3 dir=MODEL_MATRIX[2].xyz-(gantry?vec3(0.):MODEL_MATRIX[0].xyz);
	bool ns=abs(dir.z)>abs(dir.x);
	bool center=length(MODEL_MATRIX[3].xz)<62.;
	phase=center?(ns?state.zw:state.wz):(ns?state.xy:state.yx);
}

vec3 lens_rgb(vec3 x) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return x;
#else
	return pow(max(vec3(0.),x),vec3(2.2));
#endif
}

float capsule(vec2 p,vec2 a,vec2 b) {
	vec2 u=b-a;
	return length(p-a-u*clamp(dot(p-a,u)/dot(u,u),0.,1.));
}

// Two original LED figures, crossing and waiting. At distance they merge into
// small luminous dots to keep the indication legible on a mobile display.
float footway(vec2 p,float red,float px){
	float d=length(p-vec2(.009*(1.-red),.089))-.031;
	d=min(d,capsule(p,vec2(.003,.042),vec2(-.005,-.036))-.023);
	float step_out=mix(.071,.024,red);
	for(int j=0;j<2;j++){
		float s=float(j*2-1);
		d=min(d,capsule(p,vec2(-.005,-.026),vec2(step_out*s,-.105))-.014);
		d=min(d,capsule(p,vec2(0.,.033),vec2(s*mix(.072,.045,red),-.019))-.013);
	}
	return 1.-smoothstep(-px*.32,px*.32,d);
}

void fragment() {
	vec3 q=local_p;
	vec3 c=paint;
	vec3 glow=vec3(0.);
	float px=max(.002,length(fwidth(local_p)));
	bool vehicle=q.z>2.63 && q.y>5.6;
	bool crossing=q.z>.112 && q.z<.69 && q.y>2.62 && q.y<3.58;
	const vec3 front=vec3(-.7071068,0.,.7071068);
	bool board=overpass>.5;
	if ((vehicle || crossing) && (board || dot(local_n,front)>.998)) {
		float center=vehicle ? 3.330 : .272;
		if(!board) q.x=dot(q.xz-vec2(0.,center),vec2(.7071068));
		vec2 e;
		float on=0.;
		vec3 tone;
		if(vehicle) {
			float j=round(clamp(q.x*2.5,-1.,1.));
			e=vec2(q.x-j*.4,q.y-5.9);
			tone = (j<-.5)?vec3(.14,1.,.68):((j<.5)?vec3(1.,.73,.10):vec3(1.,.19,.095));
			on=1.-step(.5,abs(min(phase.x,2.)-(j+1.)));
		} else {
			float j=step(3.10,q.y);
			e=vec2(q.x,q.y-2.9-j*.4);
			float walk=(phase.x<.5 || (phase.x>2.5 && phase.y>2.5))?1.:0.;
			on=mix(walk,1.-walk,j);
			tone=mix(vec3(.21,1.,.74),vec3(1.,.21,.085),j);
		}
		float r=length(e);
		float a=1.-smoothstep(.134-px*.44,.134+px*.44,r);
		float rim=1.-smoothstep(.164,.164+px*.54,r);
		float leds=(1.-smoothstep(.001,.016,px))*.13*cos(e.x*351.)*cos(e.y*351.);
		c=mix(vec3(.198,.216,.24),vec3(.057,.067,.076),rim);
		float wave=1.;
		if(crossing && px<.10){
			wave=mix(.065+.935*footway(e,step(3.1,q.y),px),1.,smoothstep(.015,.084,px));
		}
		c=mix(c,tone*(.104+(.087+.54*on+leds+.036*e.y)*wave),a);
		glow=tone*on*(wave*a*(1.10+leds)+.24*(1.-smoothstep(.05,.244,r)));
	} else if(q.y<1.59 && abs(q.z)<.20) {
		float stripe=step(.5,fract(q.y*3.76 + q.x*2.54));
		vec3 band=mix(vec3(.16,.17,.185),vec3(.99,.74,.23),stripe);
		if(q.y<.16) { c=vec3(.23,.255,.28); }
		else if(q.y<.78) { c=mix(band,vec3(.63,.48,.24),smoothstep(.09,.31,px)); }
		else if(q.y<.85) { c=vec3(.96,.968,.94); }
		else if(q.y>1.21 && q.y<1.43) {
			c=mix(vec3(.89,.91,.92),vec3(.043,.19,.29),step(1.33,q.y));
		}
	}
	ALBEDO=lens_rgb(c);
	EMISSION=lens_rgb(glow);
	ROUGHNESS=.62;
	HB_CAP
}
