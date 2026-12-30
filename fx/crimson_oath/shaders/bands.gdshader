shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
void fragment(){
	vec2 p=UV*2.-1.;
	float y=p.y-.23*p.x*p.x;
	float t=ctrl.x;
	float wipe=shape(y+.13+.97*t,.09+.051*abs(p.x));
	wipe+=shape(y+.31+1.04*t,.028);
	wipe+=shape(y+.48+1.19*t,.19);
	wipe+=shape(y-.41+.77*t,.21);
	wipe+=shape(y-.14+.91*t,.054);
	ALBEDO=vec3(.004,0.,.009)+vec3(.036,0.,.017)*exp(-abs(p.x)*9.);
	ALPHA=sat(wipe)*power*(1.-smoothstep(.57,.96,length(p)));
}
