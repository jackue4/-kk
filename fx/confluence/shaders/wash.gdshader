shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Contact light, ebbing waves and a broken floor swirl. Local XZ plane.
void vertex() {
	vec2 p=(UV*2.-1.)*(ember?2.05:1.84);
	VERTEX=vec3(p.x,.016,p.y);
}
void fragment() {
	float t=phase.x, end=phase.w;
	vec2 p=UV*2.-1.;
	float r=length(p);
	float l=length(p*vec2(1.03,1.));
	float f=force();
	float pulse=phase.z;
	float beat=.52+.27*sin(t*9.85)+.21*sin(t*17.+.41);
	float k=(.68+.32*f)*fade(ember?.21:.148,ember?.504:.332,end);
	float root=bell(6.6*r)+.4*bell(3.48*r);
	float a=0.;
	vec3 c=heart*(.50*root+.108*bell(2.03*r))*k;
	c+=rim*bell(l*11.41)*1.6*k;
	vec2 flow=rot(p,1.87*t-r*2.77);
	vec2 eddy=curl(p*.82-t*.09);
	vec4 n=noise4(flow*.62+eddy*.20);
	if(ember) {
		vec4 b=noise4(rot(p,1.4*t-r*2.66)*.76+eddy*.16);
		float d=r+.13*(b.g-.5)+.13*(n.g-.5)+.09*eddy.x;
		float lobe=sin(d*13.-t*8.43+n.b*4.);
		float u=bell((d-.355)*4.9);
		float wave=bell((d-.36-lobe*.042)*28.);
		float flicker=smoothstep(.48,.80,n.r*.43+.68*b.g);
		c+=mix(mantle,heart,.28+.44*beat)*(wave*.28+.17*u)*flicker*k;
		c+=mantle*(.012+.091*sq(b.g))*u*(.33+.67*second())*k;
		c+=heart*bell((d-.2)*14.)*n.g*k*.41;
		a=(.12*root+.42*u*flicker)*k;
	} else {
		c+=heart*(.24*root+.18*bell(r*4.72))*k;
		c+=mix(heart,mantle,n.r)*bell((r-.37)*5.)*.065*n.g*n.g*third()*k;
		a=(.21*root+.1*bell(r*2.52))*k;
	}
	float wave=phase.z*bell((r-.44-.14*(1.-phase.z))*16.);
	c+=heart*(.12*wave*n.b+.23*root*pulse)*k;
	float mask=fade(.73,.98,r);
	ALBEDO=light_out(c*mask,a*mask);
	ALPHA=cover(a*mask);
}
