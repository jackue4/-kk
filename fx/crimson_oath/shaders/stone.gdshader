shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
#include "motion.gdshaderinc"
varying vec3 to_light;
varying float heat;
void vertex(){
	vec4 s=INSTANCE_CUSTOM;
	float u=clamp(age(s),0.,1.);
	vec3 p=path(s,u);
	float angle=u*(s.y*5.+2.)+s.z*19.;
	mat2 r=mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)));
	float sz=size_m.x*(.1+.9*pow(s.z,3.))*smoothstep(0.,.15,u)*(1.-smoothstep(.61,1.,u));
	vec3 v=VERTEX;
	v.x+=v.y*v.z*(s.x-.5)*1.61;
	v.z+=v.x*v.y*(s.z-.5)*1.42;
	v.y+=v.x*.32*(s.y-.4);
	v*=vec3(.89,.42+.79*s.y,.61+.36*s.z)*sz;
	v.xy=r*v.xy; v.yz=r*v.yz;
	VERTEX=p+v;
	to_light=(MODELVIEW_MATRIX*vec4(-p+vec3(0.,1.4,0.),0.)).xyz;
	heat=intensity*(.37+s.y)*(.23+1.-smoothstep(.1,.85,u));
}
void fragment(){
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	n*=sign(dot(n,VIEW));
	float l=max(dot(n,normalize(to_light)),0.);
	float rim=pow(1.-abs(dot(n,VIEW)),3.);
	ALBEDO=vec3(.009,.0026,.015)+vec3(.81,.016,.13)*heat*(.21*l*l*l+1.14*rim*l+.013);
}
