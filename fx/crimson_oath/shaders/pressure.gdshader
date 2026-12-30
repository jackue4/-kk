shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
void fragment(){
	vec2 p=UV*2.-1.;
	p.x+=p.y*.064;
	float s=smoothstep(-.5,.5,p.x);
	vec2 q=vec2(abs(p.x),-p.y);
	float r=length(q);
	float a=atan(q.y,q.x);
	float f=fb(vec2(q.x*5.-clock*3.7,q.y*4.-s*1.67));
	float tail=fb(vec2(a*11.+s*16.+f,r*5.-clock*6.7));
	float teeth=n2(vec2(a*49.+s*4.,r*3.-clock*6.));
	float fringe=n2(vec2(a*121.,r-clock*7.));
	float wave=ctrl.x*(.59+tail*.51+teeth*.24+fringe*.12);
	float edge=r-wave;
	float outer=shape(edge,.112)*(.23+.69*tail);
	float lines=shape(edge,.43)*smoothstep(.53,.87,tail*teeth+.36*fringe);
	float inner=1.-smoothstep(-.41,.03,edge);
	vec3 c=RUBY*(inner*(.31+f*.71)+outer*.89);
	c+=ROSE*(outer*.94+lines*1.51);
	c+=PEARL*(shape(r,.62)*inner*1.72+outer*.52*tail+lines*.78);
	c*=smoothstep(-.016,.09,q.y+.076*(f-.45));
	ALBEDO=c*power*(1.-smoothstep(.72,.99,r));
	ALPHA=1.;
}
