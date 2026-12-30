shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// Hot, curled shock front and radial ink cuts.
void fragment(){
	vec2 p=UV*2.-1.;
	float d=length(p)+.00001;
	vec2 q=p/d;
	float n=fb(q*3.7+d*.94+clock*.42);
	float eddy=fb(p*6.+q*2.8-clock*1.07+vec2(n*2.,.0));
	float teeth=fb(q*26.+d*4.-clock);
	float r=d-.62-(n-.5)*.34-(eddy-.5)*.255-(teeth-.5)*.05;
	float shell=shape(r,.15)*.5+shape(r,.037)*.8+shape(r,.015)*.48;
	float body=1.-smoothstep(-.29,.17,r);
	float dust=n2(q*51.+d*2.8);
	vec3 c=RUBY*body*(.18+.73*eddy+.19*dust)*(.36+ctrl.x);
	c+=mix(ROSE,PEARL,.34)*shell*smoothstep(.13,.62,eddy+teeth*.21);
	c+=PEARL*.67*body*shape(d,.38);
	c+=RUBY*step(.67,teeth)*shape(r,.17);
	ALBEDO=c*power*(1.-smoothstep(.82,1.,d))*(1.-ctrl.y*smoothstep(.34,.53,UV.y));
	ALPHA=1.;
}
