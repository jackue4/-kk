shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
// Several closely spaced fountains, each with a bright head and a broken tail.
uniform float elapsed;
uniform float intensity;
varying float shard;
varying float luma;
varying float tint;

vec3 trace(float u,vec4 s,float arm){
	float phi=arm*1.047198+.32+.79*u;
	float r=1.52+u*(9.6-3.8*u)+.46*sin(9.*u);
	float scatter=.15+u*.89;
	r+=(s.y-.5)*scatter*1.5;
	phi+=(s.w-.5)*.39*scatter;
	float h=sin(u*3.14159)*(3.1+cos(arm*7.)*1.61+1.7*(s.z-.5));
	h+=.28+(s.x-.5)*scatter;
	return vec3(r*cos(phi),h,r*sin(phi));
}
void vertex(){
	vec4 s=INSTANCE_CUSTOM;
	float arm=floor(s.x*6.);
	float v=fract(s.x*6.);
	float u=(elapsed-.22*s.w-.069*sin(arm*7.))/(.68+.19*s.z);
	float p=clamp(u,0.,1.);
	vec3 point=trace(p,s,arm);
	vec3 vel=point-trace(p-.008,s,arm);
	vec4 view=MODELVIEW_MATRIX*vec4(point,1.);
	vec2 dir=(MODELVIEW_MATRIX*vec4(vel,0.)).xy;
	float speed=length(dir);
	dir=(speed<.00001) ? vec2(1.,0.) : dir/speed;
	float alive=smoothstep(.0,.13,u)*(1.-smoothstep(.67,1.,u));
	float w=(.016+.128*pow(v,3.8))*alive*length(MODELVIEW_MATRIX[0].xyz);
	vec2 pos=UV*2.-1.;
	float flutter=abs(sin(21.*s.z+u*7.3));
	view.xy+=dir*pos.x*(w*1.72+speed*.32*alive)+vec2(-dir.y,dir.x)*pos.y*w*(.24+.76*flutter);
	POSITION=PROJECTION_MATRIX*view;
	shard=s.y;
	tint=v;
	luma=(.39+.91*flutter)*alive*intensity;
}
void fragment(){
	vec2 p=UV*2.-1.;
	p.y+=p.x*p.x*(shard-.5);
	float d=abs(p.x)+abs(p.y);
	float core=1.-smoothstep(.29,.67,d);
	vec3 c=mix(ROSE,PEARL,.43+.56*tint)*core*2.37+ROSE*exp(-d*3.1)*1.6;
	ALBEDO=c*luma;
	ALPHA=1.;
}
