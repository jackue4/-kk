shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
void fragment(){
	vec2 p=UV*2.-1.;
	float r=length(p);
	vec2 q=spin(clock*1.6)*p/max(.0001,r);
	float f=fb(q*2.1+vec2(12.,7.));
	float g=n2(q*6.4);
	float v=r-.79+(f-.5)*.016;
	float n=smoothstep(.12,.73,f+g*.27);
	float loops=line(v,.0031)*1.8+line(v+.012,.0013)*.79+line(v-.015-f*.02,.0021)*.43;
	float brush=shape(v+.026,.046)*smoothstep(.54,.7,f);
	vec3 c=mix(ROSE,PEARL,.22)*(loops*(.12+n)+brush*.49);
	c+=ROSE*(.61*n+.14)*exp(-abs(v)*45.);
	c+=ULTRA*.088*n*shape(v+.06,.072);
	ALBEDO=c*power;
	ALPHA=1.;
}
