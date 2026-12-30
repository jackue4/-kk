shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
uniform float clock;
uniform float power;
uniform float span;
uniform float lift;
uniform float squeeze;
varying vec3 tone;

// Follow a spiral into the hilt and leave with the hot exhaust.
// Interpolate two samples of a trajectory to stretch each particle along its own tangent.
vec3 path_at(vec4 s,float u) {
	float a=6.283185*s.x+u*(.62+2.7*s.w)+clock*.94;
	float exit_u=smoothstep(.38,1.,u);
	float rad=(.24+.76*s.y)*span;
	float r=rad*(.083+2.26*pow(max(.0,1.-u*1.73),1.57)+exit_u*(.52+.76*s.z));
	r*=1.-squeeze*.38;
	float h=lift*(.39+.61*s.w);
	float y=h*(.16*(1.-u)*sin(s.y*13.)+u*u*u*1.24);
	return vec3(cos(a)*r,y,sin(a)*r);
}
void vertex(){
	vec4 s=INSTANCE_CUSTOM;
	float u=fract(clock*(.38+.46*s.z)+s.x*99.2);
	float k=smoothstep(.0,.19,u)*(1.-smoothstep(.75,1.,u));
	vec4 center=MODELVIEW_MATRIX*vec4(path_at(s,u),1.);
	vec4 prev=MODELVIEW_MATRIX*vec4(path_at(s,u-.024),1.);
	vec2 vel=center.xy-prev.xy;
	float speed=length(vel);
	vec2 axis=speed<.00001 ? vec2(1.,0.) : vel/speed;
	float scale=length(MODELVIEW_MATRIX[0].xyz);
	float w=scale*(.009+.038*pow(s.w,2.2))*(.67+.065*lift);
	float l=w*1.39+min(speed*.91,scale*lift*.12);
	vec2 p=UV*2.-1.;
	center.xy+=(axis*p.x*l+vec2(-axis.y,axis.x)*p.y*w)*sqrt(k);
	POSITION=PROJECTION_MATRIX*center;
	tone=vec3(k,s.y,u);
}
void fragment(){
	vec2 p=abs(UV*2.-1.);
	float d=p.x*.51+p.y;
	vec3 col=mix(RUBY,ROSE,tone.y);
	col=mix(col,ULTRA,.82*step(.89,tone.y));
	float hot=smoothstep(.35,.74,tone.z);
	ALBEDO=(col*exp(-d*3.1)*1.51+mix(col,PEARL,.67*hot)*(1.-smoothstep(.15,.55,d))*1.7)*power*tone.x;
	ALPHA=1.;
}
