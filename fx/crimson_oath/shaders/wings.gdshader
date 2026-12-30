shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// Layer fast tapered tongues over the slower, billowing flame mass.
float stroke(vec2 p,float slope,float thickness,float length_t,float curve,float phase,float warp){
	float u=p.x/length_t;
	float bent=slope+curve*u+.048*sin(7.*u+phase);
	float center=p.x*bent;
	float w=(.028+thickness*pow(max(0.,sin(min(1.,u)*3.04)),1.1))*(1.-.46*u);
	float dist=abs(p.y-center+warp*.29*min(p.x,3.));
	float mask=1.-smoothstep(w*.64,w+.09,dist);
	return mask*(1.-smoothstep(.72,.98,u));
}
void fragment(){
	vec2 p=vec2((UV.x-.5)*extent.x,(1.-UV.y)*extent.y);
	float s=sign(p.x);
	p.x=abs(p.x);
	float t=clock;
	float d=length(p);
	float f=d/13.;
	p.x*=1.+.66*ctrl.w;
	if(f>1.33 || p.x<.005 || p.y<=0.){ discard; }
	float ang=atan(p.x,p.y+.0003);
	float a=fb(p*vec2(.6,.95)+vec2(-t*2.2+s*21.,-t*2.6));
	// Carry the compression front outwards along each arm, curling its trailing edge.
	float current=5.6*f-4.93*t+s*.65;
	float swell=smoothstep(-.48,.95,sin(current+.41*sin(current*1.72+s)))*smoothstep(.04,.37,f);
	float bend=.14*sin(6.*f-t*4.+s*.37)+.27*(a-.5)+.116*(swell-.43);
	float arc=ang-bend*(.24+f);
	float flow=fb(vec2(arc*8.+s*2.,f*5.2-t*4.1));
	float whorl=fb(vec2(ang*13.+s*2.+a*1.7,f*11.-t*8.));
	float streak=n2(vec2(arc*57.+s*7.,f*8.-t*6.));
	float u=arc+.092*(whorl-.5);
	float front=f-.68*(flow-.45)-.17*(streak-.5);
	float cutoff=1.-smoothstep(.53,1.15,front);
	float tongue=shape(u-ctrl.x-.17*f,.23+.14*flow)*cutoff;
	float ribbon=shape(u-ctrl.x-.17-.34*f,.032+.112*whorl)*cutoff;
	float ink=smoothstep(.17,.52,.81*flow+.29*whorl+streak*.16-f*.165);
	float fire=smoothstep(.28,.7,whorl+flow*.23);
	vec3 c=RUBY*(tongue*(.1+ink*.56+fire*.52)+ribbon*.71);
	c+=mix(ROSE,ULTRA,.32)*tongue*fire*.7*(1.-f);
	c*=.52+.69*smoothstep(.2,.61,whorl+streak*.19);
	float phase=-clock*4.74+s*.51;
	float relay=fb(vec2(u*18.+s*8.+whorl,f*10.1-t*6.4));
	float rough=(a-.5)*.74+(streak-.5)*.18+(relay-.5)*.42;
	float trail=stroke(p,.29,.71+.29*swell,14.2,.044,phase,rough*.53);
	trail+=stroke(p,.25,.36,11.1,-.054,phase+.2,rough*.36)*.54;
	trail+=stroke(p,.51,.44,13.8,-.17,phase+1.,rough*.42)*.47;
	float middle=stroke(p,.61,.96,12.7,.21,phase,rough);
	middle+=stroke(p,.77,.46,12.,-.12,phase+2.,rough*.8)*.54;
	float upper=stroke(p,1.13,1.41+.79*swell,9.,.52,phase+1.8,rough*1.8);
	float blaze=stroke(p,1.56,1.53,6.9,.29,phase+3.2,rough*1.7);
	float dash=stroke(p,.86,.074,10.,.31,phase-.42,rough*.65);
	c+=ULTRA*ctrl.y*trail*(.17+.47*ink+.21*whorl);
	c+=ROSE*(.23+.76*fire)*(middle*.39+blaze*.7);
	c+=RUBY*(.49+.63*ink)*(upper*.71+middle*.45);
	c+=mix(ROSE,PEARL,.46)*dash*smoothstep(.49,.79,whorl);
	float tear=smoothstep(.56,.81,relay+.17*(flow-.5))*(.63+.31*fire);
	c*=1.-tear*smoothstep(.16,.51,f);
	c+=mix(ROSE,ULTRA,.28)*shape(relay-.55,.041)*ink*blaze*.66;
	// Narrow licks bend back around the advancing billow and detach in its wake.
	float hook=stroke(p,.79+.118*swell,.47+.34*swell,12.3,-.25,phase+1.37,rough*.83);
	float whisk=stroke(p,.43,.17,12.8,-.24,phase+.49,rough*.63);
	float split=smoothstep(.06,.68,streak+.22*relay-.14)*(.23+.93*swell);
	c+=RUBY*hook*(.31+.67*swell)*smoothstep(.24,.59,relay+.14*whorl);
	c+=mix(ULTRA,ROSE,.14)*whisk*split*.83*ctrl.y;
	c+=mix(RUBY,ROSE,.74)*swell*split*shape(arc-.63-.17*f-.079*relay,.093)*cutoff*.79;
	c*=.88+.29*swell;
	c*=smoothstep(.0,.06,p.y)*(1.-smoothstep(.78,1.19,f-.13*flow));
	c*=1.-smoothstep(.74,1.,abs(UV.x*2.-1.));
	ALBEDO=c*power*(1.-smoothstep(.8,1.,1.-UV.y));
	ALPHA=1.;
}
