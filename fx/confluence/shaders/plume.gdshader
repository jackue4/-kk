shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Sheets of gas with a bulging waist and independently twisting tips.
// Several angular slices have different lift, twist and extinction.
varying flat float index;
varying float h;
varying float envelope;
varying float grazing;
void vertex() {
	float u=UV.x,v=UV.y*2.-1.,id=UV2.x,s=UV2.y;
	float t=phase.x, end=phase.w, f=force();
	float k=rnd(id+26.1), fine=step(3.5,id);
	float b=t*(2.13+k*.69)-4.45*u+s*TAU;
	float tip=u*(3.19+.42*k+.13*f+.156*sin(4.1*t+s*7.)+.127*sin(8.84*t-u*5.16));
	float point=smoothstep(.37,1.,u);
	float waist=sin(PI*pow(u,.88));
	float width=.11+.397*waist+.128*bell((u-.36)*4.);
	float a=s*TAU+.32*sin(b)+u*(3.+2.*k)-t*(2.1+.65*k);
	a+=.84*sin(u*5.6-t*3.1)+v*mix(1.27,.58,fine);
	float r=width*(.5+.5*k)*(.91+.14*f)*(1.+.19*sin(9.*u+b*1.8+v));
	r*=1.-.74*point;
	r+=.07*waist*sin(14.86*u-7.8*t+id)+.046*waist*cos(21.7*u-9.2*t+id*.83);
	r*=radius()*(1.-.71*smoothstep(.0,.2,end));
	vec2 x=polar(a)*r;
	x+=point*(vec2(.151*sin(7.*u-3.2*t)+.056*sin(14.*u-6.87*t),.134*cos(7.*u-3.2*t))+.07*polar(b));
	float wrinkle=.065*sin(v*3.+b*1.64+u*7.4);
	float y=tip+wrinkle*waist+.04*v*waist;
	VERTEX=vec3(x.x, y*lift()+smoothstep(.06,.34,end)*.44*u,x.y);
	envelope=launch(u)*fade(.082+.132*u,.22+.17*u,end)
		*(.64+.41*f)*(.88+.12*sin(b))*(1.+.18*phase.z);
	grazing=abs(normalize(mat3(MODELVIEW_MATRIX)*cyl(a,1.,0.)).z);
	h=u;
	index=id;
}
void fragment() {
	float v=UV.y*2.-1.,t=phase.x, id=index;
	float fine=step(3.5,id);
	vec2 p=vec2(v*.25+id*.421, h*1.09-t*.79+id*.67);
	vec2 drift=curl(p*.73+vec2(.0,t*.19));
	vec4 n=noise4(p+drift*.165);
	vec4 m=noise4(p*vec2(2.35,1.6)+drift*.28+vec2(.0,t*.132));
	float w=v+drift.x*.56+(m.g-.5)*.24;
	float d=n.r*.69+m.r*.31;
	float dissolve=d-.34*abs(w)-.24*smoothstep(.43,1.,h)+.15*n.b;
	float gas=smoothstep(.229,.636,dissolve)*(.38+.76*m.r);
	float vein=bell((w+.24+.24*drift.y)*12.4)*smoothstep(.27,.65,d);
	float sheet=bell((w+.17)*3.15)*smoothstep(.25,.72,d);
	float teeth=bell((dissolve-.48)*18.)*smoothstep(.44,.69,n.b)*bell(w*1.68);
	float k=envelope*fade(.72,1.,abs(v))*span(h,.0,.11,.72,1.)*(.26+.74*smoothstep(.0,.69,grazing));
	vec3 tint=strata(h+.019+drift.y*.33);
	tint=mix(tint,crest,smoothstep(.42,.72,h)*smoothstep(.42,.65,m.g)*.72);
	vec3 c=tint*(gas*.281+sheet*.177+teeth*.086);
	vec3 white=mix(rim,crest,smoothstep(.46,.824,h));
	c+=white*(vein*.49+sheet*.16)*(.26+fine*.76);
	c*=mix(.97,.71,fine);
	float a=k*(gas*.36+sheet*.17+vein*.164);
	ALBEDO=light_out(c*k,a);
	ALPHA=cover(a);
}
