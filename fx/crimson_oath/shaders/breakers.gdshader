shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
void fragment(){
	float h=1.-UV.y;
	float x=UV.x;
	float z=x*extent.x;
	float l=ctrl.x-x;
	float t=clock;
	float w=fb(vec2(z*.93+h*.61,h*1.76-t*7.));
	float stream=fb(vec2(z*2.5-h*4.9+w,h*5.6-t*12.));
	float v=fb(vec2(z*4.2-h*7.3,3.4*h-t*7.3));
	float front=shape(l,.25);
	float y=h/(.51+.92*front);
	float spike=1.-smoothstep(-.024,.067,y-.12-.59*(stream-.42)-.32*(w-.26)-.12*(v-.4));
	float mask=smoothstep(-.023,.03,l-.113*h+.072*(w-.49))*(1.-smoothstep(.14,.88,l)*.87);
	vec3 c=RUBY*(.27+.74*w)*shape(y,.68);
	c+=mix(ROSE,PEARL,.49*stream)*spike;
	c+=PEARL*shape(y,.093+.18*(v-.35))*1.56;
	c+=ROSE*shape(y,.23)*.52;
	ALBEDO=c*power*mask*smoothstep(.0,.068,x)*(1.-smoothstep(.96,1.,x))*(1.-smoothstep(.72,1.,h));
	ALPHA=1.;
}
