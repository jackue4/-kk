shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
void fragment(){
	float x=abs(UV.x*2.-1.);
	float edge=1.-smoothstep(.68,1.,x);
	ALBEDO=COLOR.rgb*edge*(1.3+1.7*exp(-x*5.));
	ALPHA=COLOR.a;
}
