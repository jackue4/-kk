shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
// Each strip is a travelling section of a curved jet, from ignition to the trailing tip.
// The second volley leans farther out. Inflow uses shorter strips that continually peel off the blade.
uniform float clock;
uniform float power;
uniform float scale_m = 1.0;
uniform int volley = 0;
varying vec4 trail;
varying vec4 seeds;

vec3 trajectory(vec4 s, float u, float angle, float age){
	float x=s.y;
	float y=s.z;
	float twist=(s.w-.5)*1.02;
	float spread=volley==2 ? 1.21 : 1.;
	float width=(1.75+6.6*x)*spread;
	float altitude=3.1+8.7*(1.-x)+2.5*y;
	float a=angle+twist*(u*u+.35*u);
	float r=.36+width*(.46*u+.54*u*u);
	float h=.08+altitude*u*(1.+.21*x-.24*x*u*u);
	if (volley==0) {
		a=angle+u*(.56+s.z*.64)+age*.78;
		r=(.078+u*(.48+s.y*.82)+.29*sin(u*3.1))*(.75+.71*s.z);
		h=(.19+u*(2.48+2.6*s.w));
	}
	float flick=sin(12.7*u+angle*2.31-age*10.3)*sin(u*3.14159);
	r+=flick*.242+sin(u*23.+5.*s.z+age*6.1)*u*.089;
	a+=.087*flick;
	return vec3(cos(a)*r,h,sin(a)*r)*scale_m;
}
void vertex(){
	vec4 s=INSTANCE_CUSTOM;
	float angle=s.x*TAU+float(volley)*.71;
	float dt=clock-.012-s.w*.122;
	float age=dt/(.41+s.z*.32);
	if(volley==0){
		age=fract(clock*(.76+s.w*.61)+s.x*47.);
		angle+=clock*1.6;
	}
	float k=clamp(age,0.,1.);
	float m=1.-UV.y;
	float head=1.-pow(1.-clamp(k*1.73,0.,1.),2.);
	float tail=smoothstep(.17,1.,k);
	float u=mix(tail,head,m);
	vec3 p=trajectory(s,u,angle,k);
	vec3 tangent=trajectory(s,u+.008,angle,k)-p;
	vec4 center=MODELVIEW_MATRIX*vec4(p,1.);
	vec2 dir=(MODELVIEW_MATRIX*vec4(tangent,0.)).xy;
	vec2 normal=vec2(-dir.y,dir.x)/max(.00001,length(dir));
	float width=(.34+.86*s.z)*(.18+.98*pow(max(0.,sin(m*PI)),.74));
	width*=scale_m*length(MODELVIEW_MATRIX[0].xyz);
	width*=volley==0 ? .37 : 1.12;
	float alive=smoothstep(0.,.081,age)*(1.-smoothstep(.34,.92,age));
	center.xy+=normal*(UV.x*2.-1.)*width*sqrt(alive);
	POSITION=PROJECTION_MATRIX*center;
	trail=vec4(alive,u,k,m);
	seeds=s;
}
void fragment(){
	if(trail.x<=.001 || trail.w>.995 || trail.w<.002){ discard; }
	float k=trail.z;
	float m=trail.w;
	float x=UV.x*2.-1.;
	float p=trail.y*4.7-k*5.84+seeds.y*31.;
	float billow=fb(vec2(x*1.27+seeds.x*7.1,p));
	float swirl=fb(vec2(3.2*x-billow*2.6+seeds.w*31.,p*1.61));
	float rope=n2(vec2(x*6.2+3.7*swirl+seeds.x*2.1,p*1.62-k*2.3));
	float w=abs(x+.41*(billow-.5)+.15*(swirl-.5));
	float d=w+.24*m+.69*(k-.27)-.53+.55*(swirl-.5)+.46*(billow-.42);
	float peel=smoothstep(.48,.8,rope)*smoothstep(.04,.61,w+.27*m);
	d+=.37*peel+.27*(swirl-.46);
	float flame=1.-smoothstep(-.063,.041,d);
	float hot=1.-smoothstep(-.38,-.046,d);
	float slice=shape(d-.084,.032);
	float taper=smoothstep(.0,.124,m)*(1.-smoothstep(.61,1.,m));
	float fringe=shape(d,.37);
	vec3 base=mix(RUBY,ROSE,swirl*.84);
	base=mix(base,ULTRA,smoothstep(.68,.99,seeds.w)*.81);
	vec3 c=base*(flame*.82+fringe*.44)+ROSE*slice*.41;
	c+=mix(ROSE,PEARL,.18+.59*seeds.y)*hot*(.64+.71*rope);
	c+=mix(ROSE,PEARL,.45)*shape(d+.14,.037)*smoothstep(.23,.62,billow)*.65;
	c+=base*shape(d-.14,.069)*smoothstep(.48,.86,rope)*.82;
	c*=1.-.64*peel;
	c*=1.-smoothstep(.73,1.,abs(x));
	ALBEDO=c*trail.x*power*taper;
	ALPHA=1.;
}
