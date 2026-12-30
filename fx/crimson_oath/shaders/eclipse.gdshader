shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
void fragment(){
	vec2 p=UV*2.-1.;
	float r=length(p);
	vec2 v=spin(-clock*3.9)*p/max(r,.00001);
	float a=atan(v.y,v.x);
	float f=fb(v*9.+r*1.8);
	float q=r-.49+.04*(f-.5);
	float teeth=fract(a*2.864789+r*1.08);
	float corona=shape(q,.054)+.36*shape(q,.21);
	float mask=1.-smoothstep(.0,.017,q);
	float fire=1.-smoothstep(.02,.05,q-.16*pow(teeth,2.)-.14*(f-.5));
	vec3 c=vec3(.017,.001,.023)*mask+ROSE*fire*(1.-mask)+PEARL*corona*1.22;
	c+=ULTRA*.4*shape(q-.082,.051);
	ALBEDO=c*power;
	ALPHA=mask*sat(power*2.);
}
