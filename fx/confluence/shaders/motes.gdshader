shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Each point has its own age and velocity. No simulation warm-up on rewind.
varying flat float type_id;
varying flat float seed;
varying flat float strength;
varying flat float ascent;
void vertex() {
	float t=phase.x,end=phase.w,id=UV2.x,s=UV2.y;
	float j=rnd(id+6.787), k=rnd(id+17.31), m=rnd(id+63.97);
	float dt=.56+.61*k;
	float u=fract(t*dt+s+.27*j);
	float f=force();
	float a=TAU*m+u*(1.54+1.93*j)+t*(.55+1.13*k);
	float r,h,big,ratio;
	float fine=step(ember?42.5:26.5,id);
	float intensity=span(u,.0,.12,.65,1.);
	float flicker=.76+.24*cos(t*(12.+j*15.)+id);
	if(ember) {
		h=.047+(1.66+1.82*k)*u*(1.26-.26*u)*(.39+.41*second()+.31*third());
		r=(.11+.48*u+.11*sin(t*3.4+id))*(.22+1.11*j);
		big=mix(.084+.104*sq(m),.019+.053*k,fine)*(.68+.32*second());
		ratio=(1.03+.23*j)+(1.-smoothstep(.0,.22,u))*1.47;
		intensity*=mix(.021+.063*fine,.69+.31*third(),second());
		intensity*=smoothstep(.0,.16,1.07-.72*u+.17*j);
		intensity*=fade(.09+.13*m,.31+.25*m,end);
	} else {
		h=.09+u*(1.76+1.3*k);
		r=(.19+.64*j+.12*sin(t*4.4+id))*(.51+.58*sin(2.85*u));
		big=mix(.047+.063*sq(m),.014+.028*k,fine);
		ratio=1.32+.91*j;
		intensity*=(.54+.46*f)*fade(.014+.06*m,.19+.16*m,end);
	}
	intensity*=launch(.87*u)*flicker*(1.-smoothstep(.52,.96,u)*smoothstep(.0,.18,end));
	vec3 p=cyl(a,r*radius(),h*lift());
	p+=vec3(.0,max(.0,end)*.69,.0);
	vec3 up=vec3(cos(a)*r*.58,1.,-sin(a)*r*.58);
	vec3 eye=normalize((inverse(MODELVIEW_MATRIX)*vec4(.0,.0,.0,1.)).xyz-p);
	vec3 side=normalize(cross(up,eye)+vec3(.0001));
	up=normalize(cross(eye,side));
	vec2 q=UV*2.-1.;
	float size=big*(.8+.2*flicker)*(.65+.35*intensity);
	VERTEX=p+(side*q.x+up*q.y*ratio)*size;
	seed=j;
	type_id=fine;
	strength=intensity*(.63+.92*k);
	ascent=u;
}
void fragment() {
	vec2 p=UV*2.-1.;
	float r=length(p), k=strength;
	float d=ember?mix(max(abs(p.x),abs(p.y)),r,.35):abs(p.x)+abs(p.y)*.53;
	float core=aa(d,ember?.107:.116);
	float soft=bell(r*5.54)+.21*bell(r*2.81);
	vec3 col=ember?mix(heart,mantle,ascent*.6+seed*.32):mix(heart,rim,seed);
	float star=bell(p.x*19.)*bell(p.y*2.8)+bell(p.x*2.89)*bell(p.y*23.);
	vec3 c=col*(soft*.49+star*.25*(1.-type_id))+pearl*core*(1.86+seed*1.55);
	c+=rim*bell(r*9.)*1.85;
	c+=mantle*bell(r*2.16)*.11;
	float a=(core*.8+soft*.35+bell(r*2.1)*.09)*k;
	ALBEDO=light_out(c*k*fade(.77,1.,r),a);
	ALPHA=cover(a);
}
