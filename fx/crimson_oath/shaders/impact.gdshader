shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, depth_test_disabled, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// A short local ink silhouette. No screen texture or global post-processing.
void fragment(){
	vec2 p=(UV*2.-1.)*vec2(1.,-1.);
	float d=length(p)+.0001;
	vec2 q=p/d;
	float n=n2(q*42.+floor(clock*30.))*.53+n2(q*12.+2.3)*.47;
	float a=atan(abs(p.x),p.y+.0001);
	a+=.12*d*sin(p.x*17.)+.13*(fb(q*4.+p*7.)-.5);
	float rays=shape(a-.44,.22)+shape(a-1.14,.21)*.74+shape(a-.032,.15)*.55;
	rays+=shape(a-.74,.08)*.42+shape(a-1.36,.045)*.46;
	float shape1=1.-smoothstep(-.009,.01,d-.074-(rays*.34+max(.0,n-.63)*.86)*(.33+n)+.043);
	float star=line(p.x,.0009+.00024/(.005+abs(p.y)))+line(p.y,.001+.00035/(.009+abs(p.x)));
	float wave=shape(d-ctrl.y-(n-.5)*.09,.054);
	float m=sat(shape1+star+wave*ctrl.z);
	vec3 col=mix(vec3(1.34,1.04,1.24),vec3(.021,.001,.012),abs(m-ctrl.x));
	float cut=1.-smoothstep(.0,.006,abs(d-.073-(rays*.315+max(.0,n-.63)*.87)*(.35+n)+.043));
	col+=vec3(.69,.006,.051)*cut+vec3(.12,0.,.44)*cut*smoothstep(.0,.6,p.x);
	ALBEDO=col;
	ALPHA=power*(1.-smoothstep(.63,.97,d));
}
