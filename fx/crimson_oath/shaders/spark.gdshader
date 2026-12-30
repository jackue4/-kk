shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "motion.gdshaderinc"
varying vec4 attributes;
void vertex(){
	vec4 s=INSTANCE_CUSTOM;
	float u=age(s);
	float p=clamp(u,0.,1.);
	vec3 cur=path(s,p);
	vec3 prev=path(s,p-.022);
	vec2 vel=(MODELVIEW_MATRIX*vec4(cur-prev,0.)).xy;
	float speed=length(vel);
	vec2 axis=speed<.0001 ? vec2(1.,0.) : vel/speed;
	float scale=length(MODELVIEW_MATRIX[0].xyz);
	float w=scale*size_m.x*(.29+.71*s.z*s.z);
	float k=smoothstep(0.,.033,u)*(1.-smoothstep(.51,1.,u));
	float len=max(w,speed*size_m.y);
	vec2 pos=UV*2.-1.;
	if(kind==5 || kind==2){
		axis=vec2(1.,0.);
		len=w;
	}
	vec4 center=MODELVIEW_MATRIX*vec4(cur,1.);
	center.xy+=(axis*pos.x*len+vec2(-axis.y,axis.x)*pos.y*w)*sqrt(k);
	POSITION=PROJECTION_MATRIX*center;
	attributes=vec4(k,s.x,s.z,s.w);
}
void fragment(){
	vec2 p=abs(UV*2.-1.);
	float d=length(p);
	float body=1.-smoothstep(.17,.43,p.y+p.x*.36);
	float glow=exp(-4.7*d)*(1.-smoothstep(.73,1.,d));
	float star=0.;
	if(kind==2 || kind==5){
		body=1.-smoothstep(.06,.25,p.y+p.x*.61);
		star=(exp(-p.y*42.-p.x*3.)+exp(-p.x*43.-p.y*5.))*1.5;
	}
	vec3 main=mix(vec3(1.,.002,.06),vec3(.39,.045,1.),step(.86,attributes.y));
	vec3 c=mix(main,vec3(1.,.74,.95),attributes.z*attributes.z*.69)*(body*3.2+star)+main*glow*2.;
	ALBEDO=c*attributes.x*intensity;
	ALPHA=1.;
}
