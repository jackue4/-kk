shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// Polar coordinates in the actual swing plane keep the cutting edge connected.
void fragment(){
	vec2 p=vec2(UV.x-.5,.5-UV.y)*extent;
	float d=length(p);
	float r=d/ctrl.z;
	float a=atan(p.x,p.y+.00001);
	float t=clock;
	float f=fb(vec2(d*.71-t*4.,a*5.+t*2.));
	float warp=(f-.5)*.18;
	float b=ctrl.x-a;
	float trail=b/max(ctrl.y,.005);
	float n=fb(vec2(r*5.+warp*2.,a*4.7+t*11.));
	float w=fb(vec2(r*13.8+n,a*6.3-t*11.));
	float h=n2(vec2(r*132.+w*1.7,5.8*a+t*17.));
	float body=smoothstep(-.016,.0,b)*(1.-smoothstep(.15,1.,trail+.54*(n-.5)-.22*(w-.5)));
	float edge=1.-smoothstep(.0,.094,b);
	vec3 c=mix(ULTRA,ROSE,.43+.52*w)*body*(.27+n+h*.39);
	c+=RUBY*body*(.32+.82*step(.51,n));
	c+=PEARL*body*edge*1.1;
	c+=PEARL*body*pow(h,8.)*.37;
	float blade=shape(r-.81+warp*.17,.006+.013*w)+shape(r-.89,.003);
	c+=ROSE*blade*body*2.;
	ALBEDO=c*power*smoothstep(.0,.087,r)*(1.-smoothstep(.62,1.,r+.18*(n-.5)));
	ALPHA=1.;
}
