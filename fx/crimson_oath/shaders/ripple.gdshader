shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// ctrl: main radius, turbulence, floor glow, violet
void fragment() {
	vec2 p = UV*2.-1.;
	float d = length(p);
	vec2 uv=p/max(d,.0001);
	float theta=atan(uv.y,uv.x);
	float noise=fb(uv*5.+d*2.-clock*.84);
	float f=fb(uv*13.-clock*1.6+d*7.);
	float r=d-ctrl.x-(noise-.5)*ctrl.y;
	float band=shape(r,.021+.038*f)*.54 + line(r,.004)*1.1;
	band += line(r+.037+.016*f,.0018)*.8+line(r+.088-noise*.04,.002)*.34;
	band*=smoothstep(.27,.65,noise+.24*f);
	float energy=exp(-abs(r)*16.)*(.16+f*.34);
	float wisps=shape(r+.07,.16)*smoothstep(.48,.77,fb(uv*vec2(16.,19.)+vec2(d*5.-clock*4.,clock)));
	float spot=exp(-d*4.)*ctrl.z*(.49+.91*fb(p*5.+clock));
	vec3 col=mix(RUBY,ULTRA,ctrl.w);
	ALBEDO=power*(col*(spot+energy+wisps)+mix(col,PEARL,.27)*band)*(1.-smoothstep(.86,1.,d));
	ALPHA=1.;
}
