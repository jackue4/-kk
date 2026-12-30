shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// The centre of the cut travels along a tapered helix. Its transverse axis
// rolls independently, so a wide blade can turn almost edge-on in mid-flight.
varying float shoulder;
varying float across;
varying float lift_h;
varying flat float strand;
varying float facing;

void vertex() {
	float id=UV2.x, u=UV.x, v=UV.y*2.-1., t=phase.x, end=phase.w;
	float orbit=t*8.32+.24*sin(t*6.7)+.13*sin(t*13.4);
	float h=u, a, r, y, w, roll;
	if (id<.5) {
		a=u*9.15-orbit+.65+.33*sin(8.*u-3.62*t);
		r=.165+.38*sin(2.66*u)+.064*sin(11.6*u-4.8*t);
		y=.015+1.635*u+.076*sin(11.*u-orbit*.55);
		w=.088+.158*bell((u-.41)*3.4)+.041*cos(21.*u-3.6*t);
		roll=.28+.95*sin(a*.70+t*2.4+u*1.1);
	} else if (id<1.5) {
		a=u*7.64-orbit*1.12+3.46+.3*sin(6.*u-3.2*t);
		r=.23+.40*sin(2.35*u)+.075*cos(u*9.+t*4.);
		y=.09+1.52*u+.052*sin(a*1.65);
		w=.042+.072*bell((u-.46)*4.);
		roll=.45+1.37*cos(a*.56-t*.9);
	} else {
		a=u*5.54-orbit*.74-1.71;
		r=.38+.31*sin(2.8*u)+.037*sin(a*3.5);
		y=.48+1.45*u+.075*sin(a+.64*t);
		w=.035+.05*bell((u-.53)*4.6);
		roll=.6+.82*cos(a*1.3);
	}
	float wind=smoothstep(.0,.132,end);
	float curve=max(.0,sin(PI*u));
	float scale_r=(.91+.11*force())*radius();
	r*=scale_r*(1.-.79*wind);
	w*=curve*(1.+phase.z*.13)*(.96+.11*force());
	w*=1.+.26*sin(12.4*u-4.53*t)+.125*sin(27.*u-8.*t);
	a+=.12*wind;
	y*=lift()*(1.-.39*wind);
	r+=v*w*sin(roll);
	y+=v*w*cos(roll);
	VERTEX=cyl(a,r,max(.014,y));
	lift_h=h;
	across=v;
	strand=id;
	facing=normalize(mat3(MODELVIEW_MATRIX)*cyl(a,1.,0.)).z;
	shoulder=launch(.39*u)*smoothstep(.0,.12,u)*fade(.86,1.,u)
		*fade(.0,.095+.028*u,end)*(id>1.5?(.19+.57*second()):1.);
}

void fragment() {
	float u=UV.x, v=across, t=phase.x, id=strand;
	vec2 p=vec2(u*2.62-t*.76,v*.115+id*.37);
	vec4 m=noise4(p);
	vec4 n=noise4(p*vec2(2.72,1.8)+m.gb*.085);
	float x=v+(m.g-.5)*.66+(n.r-.5)*.11;
	float cut=.48+.34*(m.r-.45)+.14*(n.r-.5);
	float visibility=.79+.34*sin(16.7*u-t*7.12+id*2.4)+.43*(m.g-.5)+.42*(n.g-.5);
	if(id>.5) visibility-=id<1.5?.49:.57;
	float flake=smoothstep(.12,.27,visibility);
	float body=aa(x,cut)*flake;
	float split=aa(x-.54,.032+.019*n.a)*smoothstep(.27,.73,n.g);
	float line=aa(x+cut*.87,.061)*(.42+.58*n.a);
	float edge=aa(x-.13,.05)+aa(x+.024,.016);
	float f=smoothstep(-.85,.76,facing);
	float b=.52+.21*cos(13.*u-t*5.2)+.48*smoothstep(.48,.70,m.r);
	float stripe=bell((x+.12+.17*(m.g-.5))*2.2);
	float white=smoothstep(.28,.67,visibility)*(.58+.42*b)*(.41+.59*stripe);
	vec3 tone=mix(heart,rim,smoothstep(.10,.85,lift_h));
	vec3 c=mix(tone*.79,pearl*1.53,white)*body;
	c+=tone*(.19*bell(x*1.77)+.105*bell(x*4.3))*smoothstep(.03,.72,visibility);
	c+=(rim*split*1.5+pearl*(edge*.62+line*1.31))*max(.0,visibility);
	c+=mantle*bell((x-cut*.85)*9.1)*flake*.42;
	c+=(heart*.28+mantle*.11)*bell((x+cut*.79)*4.6)*flake;
	float k=shoulder*(.9-.24*f);
	float a=(body*.83+line*.4*flake+.15*split)*k;
	ALBEDO=light_out(c*k,a);
	ALPHA=cover(a);
}
