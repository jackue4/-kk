shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// A long soft wake forks into a shorter, very bright head before it detaches.
// Each sheet samples a small interval of the same accelerating path.
varying flat float strength;
varying flat float seed;
varying float progress;
varying float surface;
void vertex() {
	float id=UV2.x,s=UV2.y,u=UV.x,v=UV.y*2.-1.;
	float j=rnd(id+7.88), k=rnd(id+16.17);
	float t=phase.x, end=phase.w;
	float age=fract(t*(ember?1.32+.56*k:1.18+.52*k)+s);
	float env=span(age,.0,.13,.63,1.);
	float h=mix(.05,.27,j)+age*(.42+.58*age)+(u-1.)*(.22+.26*k);
	float slot=clamp(h,0.,1.2);
	float a=s*TAU-t*(1.34+1.23*j)+slot*(3.5+1.49*k);
	float r,y;
	if(ember) {
		r=.075+(.07+.27*k)*slot+.048*sin(slot*9.-t*2.);
		y=slot*(.63+.85*j)*(.24+.39*second()+.47*third());
		env*=.16+.31*second()+.61*third();
	} else {
		r=(.15+.47*j)*(.44+.67*sin(PI*slot))+.08*sin(9.*slot+k*TAU);
		y=slot*(1.96+.99*k);
		env*=.42+.31*second()+.27*third();
	}
	float sway=sin(u*PI);
	float width=(.04+.14*k)*sway*(1.22-.54*u);
	float twist=.61+.46*sin(a+u*1.5);
	r*=radius()*(1.-.51*smoothstep(.0,.235,end));
	VERTEX=cyl(a,r+twist*v*width,y*lift()+.025)+cyl(a+PI*.5,(1.-twist)*v*width,0.);
	strength=env*launch(.22+.57*age)*fade(.038,.165+j*.16,end);
	progress=h;
	surface=sway;
	seed=s;
}
void fragment() {
	float u=UV.x, v=UV.y*2.-1.,t=phase.x;
	vec2 p=vec2(seed*2.6+.095*v,.53*progress-t*.69);
	vec4 noise=noise4(p);
	float x=v+.51*(noise.g-.5)+.16*(noise.r-.5);
	float glint=bell((u-.72)*4.7);
	float crack=aa(x,.024+.055*glint)*smoothstep(.34,.67,noise.b+.21*glint);
	float flame=bell(x*2.29)*(.37+.82*noise.r);
	float fork=aa(x+.31+.12*(u-.36),.038)*bell((u-.42)*4.6)*noise.g;
	float k=surface*strength*span(progress,.0,.09,.68,1.07);
	vec3 color=ember?mix(rim,heart,progress):mix(heart,rim,smoothstep(.06,.67,progress));
	vec3 c=color*flame*(ember?.59:.37)+mix(rim,pearl,glint)*crack*(.53+glint)+rim*fork;
	c+=rim*glint*bell(x*6.85)*.31;
	float a=k*(flame*.29+crack*.71);
	ALBEDO=light_out(c*k,a);
	ALPHA=cover(a);
}
