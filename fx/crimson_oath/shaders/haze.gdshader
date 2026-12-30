shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// A low, backlit front of dust, ground-anchored and softly torn at the top.
void fragment(){
	vec2 p=vec2(UV.x*2.-1.,1.-UV.y);
	float t=clock;
	float x=abs(p.x);
	float u=x-.11*t;
	vec2 st=vec2(u*5.+smoothstep(-.21,.21,p.x)*1.75,p.y*2.2-t*.49);
	float f=fb(st);
	float b=fb(st*2.+vec2(.83*f,f*2.7));
	float a=fb(st*4.+b*.8);
	float q=p.y-.34*b-.26*f-.12*a+.29*x;
	float body=1.-smoothstep(-.09,.23,q);
	float mist=1.-smoothstep(-.26,.47,q);
	float edge=shape(q+.08,.14);
	float fade=smoothstep(0.,.08,p.y)*(1.-smoothstep(.54,1.,x));
	float lit=exp(-x*4.2);
	vec3 c=vec3(.016,.002,.022)*body+RUBY*lit*(.16+.19*a+.51*b)*mist;
	c+=ROSE*.18*edge*f*(1.-x);
	c+=vec3(.014,.005,.041)*mist*a;
	ALBEDO=c*power*fade;
	ALPHA=sat(power*body*fade*.79);
}
