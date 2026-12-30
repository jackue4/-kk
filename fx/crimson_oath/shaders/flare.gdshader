shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// ctrl: cross, diagonal, violet, soft aura
void fragment(){
	vec2 p = UV*2.-1.;
	float r = length(p);
	float edge = 1.-smoothstep(.75,1.,r);
	vec2 q=abs(p);
	vec2 d=abs(spin(.7854)*p);
	float x = q.y/(.0012+.00021/(.012+q.x));
	float y = q.x/(.0012+.00016/(.012+q.y));
	float rays=exp(-x-q.x*3.)*5.8+exp(-y-q.y*8.)*3.2;
	float diag=exp(-min(d.x,d.y)*300.-r*9.)*3.8;
	float jitter=fb(p*6.+clock)*.45+.73;
	vec3 color=mix(RUBY,ULTRA,ctrl.z);
	vec3 c=color*exp(-r*6.2)*jitter*ctrl.w + ROSE*exp(-r*14.)*ctrl.w;
	c+=mix(ROSE,PEARL,.23)*(rays*ctrl.x*.81+diag*ctrl.y);
	c+=PEARL*(exp(-r*63.)*8.+exp(-r*154.)*25.)*ctrl.x;
	ALBEDO=c*power*edge;
	ALPHA=1.;
}
