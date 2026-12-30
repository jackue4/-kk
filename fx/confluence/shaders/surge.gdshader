shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Expanding, torn lip of heat, with a slow breath followed by a rapid expansion.
varying float intensity;
varying flat float sector;
varying float travel;
void vertex() {
	float u=UV.x,v=UV.y*2.-1.,s=UV2.y,id=UV2.x;
	float t=phase.x, end=phase.w;
	float cycle=1.44*t+.067*sin(4.6*t);
	float age=fract(cycle-.066*s+step(3.5,id)*.48);
	float spread=1.-pow(1.-age,1.52);
	float a=1.92*t+1.571*mod(id,4.)+s*.38+u*(1.15+.83*s)-age*.28;
	float edge=sin(3.*a-2.14*t)+.58*sin(6.*a+t);
	float peak=span(age,.0,.18,.38,1.);
	float r=.12+(1.04+.43*second())*spread;
	r+=edge*.068+.045*sin(13.*u+t);
	float h=.018+.49*age*age+.07*edge*age+.14*pow(u,4.);
	float flare=(1.02-.55*age)*sin(PI*u);
	r+=v*flare*.26;
	h+=v*flare*(.035+.27*age);
	VERTEX=cyl(a,r*radius(),max(.016,h*(.72+.25*force())));
	intensity=peak*(.89+.39*phase.z)*fade(.097,.39,end);
	sector=id;
	travel=age;
}
void fragment() {
	float v=UV.y*2.-1.,u=UV.x,t=phase.x;
	vec2 p=vec2(1.16*u-.22*t,v*.21+sector*.44-travel*.53);
	vec4 n=noise4(p+curl(p*.67)*.12);
	vec4 m=noise4(p*1.93+vec2(.24,.11*t));
	float x=v+.54*(n.g-.48)+.32*(m.r-.5);
	float veil=bell(x*2.48)*smoothstep(.21,.73,n.r);
	float flick=smoothstep(.34,.76,n.b*.52+m.g*.48);
	float lip=aa(x-.25,.088+.13*n.r)*flick;
	float hook=aa(x-.53,.032)*smoothstep(.31,.72,m.r);
	float k=intensity*span(u,.0,.23,.76,1.)*fade(.79,1.,abs(v));
	vec3 c=mix(heart,mantle,travel*.84)*(veil*.63+lip*.61);
	c+=mix(rim,heart,travel)*(lip+hook)*(.68+.73*m.g);
	float a=k*(.42*veil+.64*lip+.33*hook);
	ALBEDO=light_out(c*k,a);
	ALPHA=cover(a);
}
