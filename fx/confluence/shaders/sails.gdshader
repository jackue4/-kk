shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Pinched flares unroll from the feet. Shells bulge asymmetrically, then
// evanesce from the top so the next wave is visible between the large lobes.
varying flat float index;
varying float intensity;
varying float height;
varying float light_angle;
varying float curve;
void vertex() {
	float t=phase.x,u=UV.x,v=UV.y*2.-1.,id=UV2.x,s=UV2.y;
	float end=phase.w;
	float j=rnd(id+3.15), k=rnd(id+44.87), f=force();
	float age=fract(t*(1.06+.49*j)+s+id*.14);
	float rise=smoothstep(.0,.86,age);
	float starting=smoothstep(.0,.19,age)*fade(.61,1.,age);
	float tall=step(4.5,id);
	float a=TAU*s+t*(1.52+.76*k)+.45*sin(t*2.5+id)+.78*u;
	a+=v*(.52+.56*j)*(.85+.15*u);
	float q=u*(.9+.12*sin(a*2.+t*.8)+.095*cos(a*3.-t*1.42));
	float r,h;
	if(ember) {
		float dim=.70+.44*k+1.07*tall;
		h=.035+q*(.22+dim*(.43+.79*rise)*(.22+.31*second()+.39*third()));
		r=.107+.14*k+(.91+.153*sin(t*4.26+s*5.))*(1.-sq(1.-u));
		r*=.72+.19*rise+.22*second();
		r+=u*.13*sin(4.3*u-.58+t*2.58+id);
		intensity=starting*(.67+.48*second())*(tall>.5?second()*.71:1.);
	} else {
		float dim=1.23+.77*j;
		h=.14+dim*q*(.43+.75*rise);
		r=.25+u*(.84+.49*k+.29*rise)+.1*sin(u*5.8-id+1.7*t);
		intensity=starting*(.46*second()+.54*third());
	}
	h*=lift();
	h+=smoothstep(.0,.32,end)*u*(ember?.09:.36);
	r*=radius()*(1.-.19*smoothstep(.025,.33,end));
	VERTEX=cyl(a,r,h);
	light_angle=abs(normalize(mat3(MODELVIEW_MATRIX)*cyl(a,1.,-.12)).z);
	intensity*=launch(.35*u)*fade(ember?.096:.012,ember?.47:.245,end)*(1.+.21*phase.z);
	height=u;
	curve=age;
	index=id;
}
void fragment() {
	float v=UV.y*2.-1., u=height, t=phase.x, id=index;
	vec2 p=vec2(v*.27+id*.34,u*.49-t*.89+id*.5);
	vec2 dr=curl(.8*p+.32);
	vec4 n=noise4(p+dr*.17);
	vec4 b=noise4(p*vec2(2.71,1.5)+dr*.23+vec2(-.08*t,t*.25));
	float x=v+.25*(n.g-.5)+.08*(b.r-.5);
	float d=n.r*.61+.39*b.r;
	float vane=bell((x+.15)*1.47);
	float fil=bell((x+.44)*10.6)+.33*bell((x+.33)*23.);
	float root=fade(.17,.94,u);
	float s=d*.74+n.b*.23+.235*vane-.38*u;
	float mist=smoothstep(.16,.65,s)*(.42+.58*n.g);
	float border=bell((s-.49)*19.)*smoothstep(.49,.75,n.g);
	float k=intensity*span(u,.0,.145,.59,1.)*fade(.52,1.,abs(v))*(1.0-.47*light_angle);
	float flash=bell((u-.67*curve)*3.8);
	vec3 col;
	float a;
	if (ember) {
		vec3 fire=mix(heart,mantle,smoothstep(.13,.57,u));
		fire=mix(fire,crest,smoothstep(.49,1.,u));
		col=fire*(mist*.73+vane*.214+border*.115)*(.68+.39*flash);
		col+=mix(rim,heart,u)*(fil*.52+.08*vane)*(.24+root)*smoothstep(.29,.77,d);
		col+=rim*sq(root)*vane*mist*.49;
		a=(mist*.42+vane*.21+fil*.19)*k;
	} else {
		vec3 tint=mix(heart,mantle,u*.87);
		col=tint*(mist*.53+vane*.12+border*.049)*(.53+.63*flash);
		col+=rim*fil*.14*d*root;
		a=(mist*.35+vane*.095)*k;
	}
	ALBEDO=light_out(col*k,a);
	ALPHA=cover(a);
}
