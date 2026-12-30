shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
void fragment(){
	float t=clock;
	float p=1.-UV.y;
	float z=p*extent.y;
	float x=(UV.x-.5)*extent.x;
	float f=fb(vec2(x*1.8,z*.61-t*4.));
	float g=fb(vec2(x*1.4,z*2.96+t));
	float u=abs(x)+.26*(g-.46);
	float streak=n2(vec2(x*12.+g*1.7,z*.85-t*13.));
	float hot=exp(-u*5.);
	float r=u-.66-.87*(f-.5)-.64*(g-.44);
	float fork=shape(r,.069)*smoothstep(.13,.53,f);
	float narrow=shape(x+.24*(fb(vec2(z*1.7,43.))-.5),.125+.12*streak);
	float l=ctrl.x-p;
	float head=shape(l,.18);
	float travel=smoothstep(-.045,.025,l)*(1.-smoothstep(.1,.77,l)*.88);
	vec3 c=PEARL*(narrow*2.7+hot*.59);
	c+=ROSE*(exp(-u*1.9)*1.32+fork*.84);
	c+=RUBY*(f+.16)*shape(u,2.7)*(1.+head);
	c+=ULTRA*line(r-.22,.027)*g*.53;
	c+=mix(ROSE,PEARL,.44)*smoothstep(.65,.95,streak)*shape(u,1.95)*head;
	ALBEDO=c*travel*power*smoothstep(.0,.058,p)*(1.-smoothstep(.94,1.,p));
	ALPHA=1.;
}
