shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Fine, broken trails. In the blue vortex they taper together at the top.
// In the ember charge they peel outward and cross the sparks.
varying flat float strand;
varying float gate;
varying float tone_h;
varying float roll;
void vertex() {
	float u=UV.x,v=UV.y*2.-1.,id=UV2.x,s=UV2.y;
	float t=phase.x, end=phase.w;
	float j=rnd(id+10.12), k=rnd(id+58.67);
	float dir=ember && id>2.5?-1.:1.;
	float turn=ember?5.87+1.51*j:5.24+1.64*j;
	float h=u;
	float a=(u*turn-t*(3.76+j*2.44))*dir+s*TAU;
	float r,y,w,opa;
	float bulge=sin(PI*u);
	if (ember) {
		float z=fract(.26*s+.386*j+t*(.61+k*.16));
		y=.21+u*(2.82+.67*j)+.19*sin(u*6.24+t*3.+id);
		r=.36+.438*bulge+.11*sin(u*8.7-t*4.+k*4.)+.13*s;
		r*=.96+.09*sin(.8*a-t*1.41);
		a+=.19*sin(t*4.+u*5.+id);
		float part=bell((z*1.57-.27-u)*4.6);
		opa=(.174+.88*part)*span(u,.0,.24,.77,.978)*third();
		w=.048+.069*part;
	} else {
		y=.36+(2.6+.67*j)*u+.085*sin(7.4*u+t*3.9+id);
		r=(.57+.36*bulge+.117*s)*(.79+.24*k);
		r*=.96-.86*smoothstep(.38,1.,u);
		r+=.071*sin(11.*u-4.56*t+id*.4);
		a+=.34*sin(u*5.7-2.9*t+id*.34);
		opa=span(u,.0,.21,.66,.989)*(.53+.44*force());
		w=(.062+.023*j)*(1.-.51*u);
	}
	float drop=smoothstep(.0,ember?.285:.12,end);
	r*=radius()*(1.-drop*(ember?.08:.76));
	y*=lift();
	vec3 p=cyl(a,r,y+drop*u*.43);
	vec3 tangent=cyl(a+PI*.5,r*dir*turn,3.);
	vec3 to_eye=normalize((inverse(MODELVIEW_MATRIX)*vec4(.0,.0,.0,1.)).xyz-p);
	vec3 twist=normalize(cross(tangent,to_eye)+vec3(.0001));
	float flip=.7+.3*sin(a*1.56+t*5.21+id);
	VERTEX=p+twist*w*flip*v;
	gate=opa*launch(.4+.56*u)*fade(ember?.087:.01,ember?.4:.19,end);
	tone_h=u;
	roll=flip;
	strand=id;
}
void fragment() {
	float u=UV.x,v=UV.y*2.-1.,t=phase.x,id=strand;
	vec4 n=noise4(vec2(1.83*u-.61*t,id*.24+v*.043));
	vec4 y=noise4(vec2(4.87*u-t*.69,id*.38+v*.056));
	float x=v+(n.g-.5)*.73+(y.r-.5)*.26;
	float sweep=.5+.5*sin(16.2*u-6.8*t+id*2.78+n.g*2.);
	float sweep2=.5+.5*cos(9.51*u-t*4.41+id*2.45+1.8*y.b);
	float visible=smoothstep(.41,.675,n.r*.45+y.g*.28+.28*sweep+.115*sweep2);
	float strength=smoothstep(.29,.66,sweep*.42+n.g*.64);
	float width=(.026+.118*strength)*(1.+.18*sin(46.*u-t*9.));
	float vein=aa(x,width)*(.3+.73*roll);
	float tail=aa(x+.254,.024)*smoothstep(.39,.71,y.b);
	float k=visible*gate;
	vec3 color=ember?mix(crest,mix(mantle,heart,.58),strength):mix(rim,mantle,smoothstep(.23,.78,tone_h));
	vec3 c=color*((vein*1.39+tail*.61)*(.5+strength)+.189*bell(x*2.97));
	c+=mix(rim,pearl,ember?.09:.75)*aa(x+.042,.038)*strength*.95;
	c*=ember?.54:.78;
	float a=k*(vein*.69+.18*bell(x*4.));
	ALBEDO=light_out(c*k,a);
	ALPHA=cover(a);
}
