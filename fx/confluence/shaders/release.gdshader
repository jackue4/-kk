shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Cyan needles contract from a hemisphere. Amber beams open from the centre,
// hold their heading and fold back to a fine line.
varying flat float amount;
varying flat float seed;
varying flat float filament;
void vertex() {
	float id=UV2.x, end=phase.w, j=rnd(id+3.87), k=rnd(id+10.52);
	float u=UV.x,v=UV.y*2.-1.;
	float small=step(ember?8.5:15.5,id);
	float a=id*2.399963+.62*k;
	float elevation=ember?(.08+1.19*sq(j)):(.085+1.325*pow(fract(.12+id*.673+.13*j),1.47));
	if(ember && id<4.5) elevation=.048+.052*k;
	vec3 dir=cyl(a,cos(elevation),sin(elevation));
	vec3 root=vec3(.0,.103,.0);
	vec3 eye=normalize((inverse(MODELVIEW_MATRIX)*vec4(.0,.0,.0,1.)).xyz-root);
	vec3 side=normalize(cross(dir,eye)+vec3(.0001));
	float x,w,b;
	if(ember) {
		float t=end-.033*k;
		float open=smoothstep(.0,.057,t);
		float fold=1.-smoothstep(.076,.37+.048*j,t);
		x=u*(3.52+1.49*k)*open*(.86+.14*fold);
		w=(.18+.48*j)*u*fold*(small>.5?.143:1.);
		b=open*fade(.177,.343+.046*j,t)*(.71+.38*k);
	} else {
		float t=end-.018*j-.017*small;
		float prog=sat(t/(.224+.052*k));
		float origin=(2.48+1.72*k)*(1.-pow(prog,1.31));
		float len=(.32+.486*j)*(1.+.38*prog);
		x=max(.0,origin+(u-.5)*len);
		w=.056+.063*k;
		if(small>.5) {
			w*=.48;
			x*=.79;
		}
		b=span(t,.0,.035,.205+.041*k,.256+.049*k)*(1.-small*.24);
	}
	b*=(.67+.33*force())*smoothstep(.13,.64,length(cross(dir,eye)));
	VERTEX=root+dir*x+side*v*w;
	amount=b;
	seed=k;
	filament=small;
}
void fragment() {
	float u=UV.x,v=UV.y*2.-1.;
	float k=amount;
	vec3 c;
	float a;
	if(ember) {
		float key=span(u,.0,.048,.41,1.);
		float split=bell((v-.85)*32.)+.56*bell((v+.52)*43.);
		float groove=bell(v*4.)+.18*bell((v+.53)*22.);
		float shape=aa(v,.85)*(.53+.47*fade(.41,.91,abs(v)));
		c=mix(heart,rim,.48+.44*seed)*(.13*shape+.056*groove+.068*split);
		c+=pearl*bell(v*29.)*.041;
		c*=key*(.93-.46*filament);
		a=key*k*.095*shape;
	} else {
		float key=pow(max(.0,sin(PI*u)),1.44);
		float line=aa(v,.086*key)*key;
		c=mix(heart,rim,seed)*(bell(v*2.32)*.35+bell(v*6.43)*.77)*key;
		c+=pearl*line*2.03+rim*bell(v*19.)*key;
		a=(line*.76+.24*bell(v*4.1))*key*k;
	}
	ALBEDO=light_out(c*k,a);
	ALPHA=cover(a);
}
