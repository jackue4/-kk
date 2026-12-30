shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
uniform float clock;
uniform float power;
uniform float spread;
uniform float lift;
varying float tilt;
void vertex(){
	vec4 s=INSTANCE_CUSTOM;
	float a=s.x*6.283185;
	float u=1.-UV.y;
	float w=(.36+.95*s.y)*(.3+.7*sin(u*2.6))*(1.-pow(u,4.));
	float radius=(.81+u*(2.7+s.z*2.5))*spread;
	float h=(.2+(.35+2.3*s.w*s.w)*u*u)*lift;
	float shift=(UV.x-.5)*2.*w+u*(s.z-.42)*1.36;
	tilt=s.z;
	VERTEX=vec3(radius*cos(a)-shift*sin(a),h+shift*(s.y-.46)*.41,radius*sin(a)+shift*cos(a));
}
void fragment(){
	float u=1.-UV.y;
	float n=fb(UV*vec2(4.1,2.)+vec2(tilt*31.,clock*.63));
	float edge=abs(UV.x*2.-1.)+.27*(n-.5)+smoothstep(.54,1.,u)*.47;
	float mask=1.-smoothstep(.91,.98,edge);
	vec3 col=mix(vec3(.009,.001,.008),vec3(.087,.001,.013),tilt);
	col+=RUBY*(.26*pow(n,3.)+.6*shape(edge-.83,.083));
	col+=ROSE*.61*shape(u-.16,.28)+mix(ROSE,PEARL,.21)*shape(edge-.94,.057);
	col+=PEARL*shape(u-.94,.068)*.57;
	ALBEDO=col*power*mask;
	ALPHA=sat(power*1.8)*mask;
}
