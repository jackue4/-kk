shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
#include "flow.gdshaderinc"

// Soft backscatter. The main silhouettes are separate three-dimensional strips.
varying float kind;
varying float altitude;
void vertex() {
	float id=UV2.x, t=phase.x, end=phase.w;
	vec2 p=UV*2.-1.;
	float f=force();
	float y, w, h;
	if(id<.5) {
		y=ember?.17:.18;
		w=ember?1.09:.92;
		h=ember?.64:.73;
	} else {
		y=ember?.56:1.54;
		w=ember?.83:1.04;
		h=ember?1.41:2.05;
	}
	float turn=1.+.044*sin(7.*t+id)+.062*sin(12.23*t);
	w*=radius()*turn*(.78+.22*f)*(1.-.63*smoothstep(.01,.23,end));
	h*=lift();
	y*=lift();
	vec3 side=normalize(inverse(mat3(MODELVIEW_MATRIX))*vec3(1.,0.,0.));
	vec3 up=normalize(inverse(mat3(MODELVIEW_MATRIX))*vec3(0.,1.,0.));
	VERTEX=vec3(.0,y,.0)+side*p.x*w+up*p.y*h;
	kind=id;
	altitude=VERTEX.y;
}
void fragment() {
	vec2 p=UV*2.-1.;
	float t=phase.x, r=length(p), end=phase.w;
	float f=force();
	float shell=bell(r*2.63);
	float base=(.54+.46*f)*(1.+.48*phase.z);
	vec3 c;
	float a;
	if(kind<.5) {
		float pinch=smoothstep(.15,.21,end)*fade(.21,.29,end);
		float k=base*fade(ember?.115:.165,ember?.42:.353,end);
		c=heart*(.38*shell+.21*bell(r*1.62))*k;
		c+=rim*bell(r*6.14)*(1.1+pinch*.8)*k;
		c+=pearl*bell(r*12.)*(1.63+pinch)*k;
		a=shell*.27*k;
	} else {
		vec2 uv=vec2(p.x*.32,p.y*.65-t*.45);
		vec4 n=noise4(uv+curl(uv*.6)*.26);
		float h=p.y*.5+.5;
		float d=p.x+(n.g-.48)*.34;
		float z=length(vec2(d*(1.12+1.1*sq(h)),p.y*.72));
		float vapour=(.12+.58*n.r+.22*n.b)*bell(z*2.12);
		float k=base*launch(h)*fade(.0,ember?.313:.28,end)*(ember?.08+.91*f:1.);
		vec3 color=ember?mix(heart,mantle,h+.01):strata(h+.022);
		c=color*(vapour*.445+.096*bell(z*1.56))*k;
		if (ember) { c+=rim*bell((d+.035)*10.7)*bell(p.y*1.92)*.36*k; }
		a=bell(z*2.)*.14*k;
	}
	float gate=fade(.68,1.,r)*smoothstep(.002,.205,altitude);
	ALBEDO=light_out(c*gate,a*gate);
	ALPHA=cover(a*gate);
}
