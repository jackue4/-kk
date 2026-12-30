shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Irregular rotating crescents. An inner pool breaks into scoops and thin detached rims.
varying flat float petal;
varying float gain;
varying float angle;
void vertex() {
	float t=phase.x,u=UV.x,v=UV.y*2.-1.,id=UV2.x,s=UV2.y;
	float a,r,h,w;
	float end=phase.w, f=force();
	float k=rnd(id+8.23);
	float cycle=t*(1.31+.32*s)+s*3.4;
	float run=fract(cycle);
	float pulse=sin(PI*run);
	float fade_in=span(run,.0,.08,.76,1.);
	float b=max(.0,sin(PI*u));
	if(id<3.5) {
		a=t*(4.21+k*2.9)+s*TAU+u*(3.24+1.81*k);
		float lift_arc=.5+.5*sin(TAU*cycle);
		r=.089+.173*k+.33*lift_arc+.49*u;
		h=.019+.13*sq(u)+.041*sin(a*2.5-.7*t)+.064*b*lift_arc;
		w=(.127+.113*k)*b;
		gain=(.43+.35*sq(pulse))*(.78+.20*f);
	} else {
		a=t*(2.4+2.11*k)+s*TAU+u*(1.71+2.12*s);
		r=.31+.45*run+.355*u+.22*k;
		h=.017+.24*sq(u)+.053*sin(a*2.+t)+.133*run*u;
		w=(.105+.141*k)*b;
		gain=fade_in*(.69+.37*second());
	}
	float turn=sin(a*2.1-u*5.-t*2.05);
	r+=.052*sin(3.*a-t*4.)+.025*sin(6.*a-t*2.);
	r+=v*w*(.90-.18*turn);
	h+=v*w*(.36+.17*turn)+.185*pow(u,5.)*(.52+.48*turn);
	float expansion=sin(9.05*t+u*.64+.42*sin(4.6*t)-.3);
	gain*=.79+.21*expansion;
	r*=radius()*(.85+.15*f+.136*expansion)*(1.-.29*smoothstep(.15,.49,end));
	h*=(.67+.33*f+.245*expansion);
	VERTEX=cyl(a,r,max(.021,h));
	petal=id;
	gain*=fade(.19+.06*s,.38+.139*k,end)*(1.+phase.z*.42);
	angle=a;
}
void fragment() {
	float t=phase.x,v=UV.y*2.-1.,u=UV.x,id=petal;
	vec2 p=vec2(u*1.43+t*.48,v*.27+id*.31);
	vec4 n=noise4(p);
	vec4 m=noise4(p*vec2(2.76,1.37)+n.gb*.18);
	float torn=(n.r-.5)*.59+(m.r-.48)*.40+.056*sin(u*33.+id*6.);
	float x=v+torn;
	float h=.28+.44*n.g-.28*m.b;
	float k=span(u,.0,.14,.89,1.)*fade(.79,1.,abs(v))*gain;
	float flame=aa(x,h)*smoothstep(.401,.55,n.r*.45+m.g*.41+m.a*.25);
	float edge=aa(x-h+.013,.033+.081*m.g)*smoothstep(.29,.64,n.g);
	float brush=bell((x+.02)*2.6)*(.68+.61*m.g);
	float fleck=aa(x-.66,.054)*smoothstep(.38,.71,n.r*.67+m.r*.46);
	float glint=.58+.42*sin(angle*1.77-t*8.38+n.g*2.);
	vec3 c=mix(mantle,heart,n.b*.67)*brush*.34;
	c+=mix(heart,rim,.16+.55*glint)*flame*(.71+.66*glint);
	c+=(rim*1.13+pearl*glint*.43)*edge+heart*fleck*1.08;
	c+=mantle*bell((x-h)*3.6)*(.17+.15*glint);
	float a=k*(brush*.23+flame*.66+edge*.44);
	ALBEDO=light_out(c*k,a);
	ALPHA=cover(a);
}
