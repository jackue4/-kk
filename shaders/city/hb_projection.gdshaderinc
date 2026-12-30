// Continue the real sun past the cascade using the 2 m field also used for
// storefront reflections. Height zero is -12 m. No extra pass, light or viewport.
uniform vec4 hb_beam=vec4(0.);
uniform float hb_strength=0.;
uniform bool hb_cuts=false;
uniform sampler2D hb_limits : hint_default_white, filter_nearest, repeat_disable;

float hb_shadow_sample(vec2 cell, float y, float softness) {
	float height=textureLod(hb_center,cell,0.).r;
	if(hb_cuts) {height=min(height,textureLod(hb_limits,cell,0.).r);}
	float delta=height*255.-12.-y;
	return smoothstep(-softness,softness,delta);
}

float hb_street_beam(vec2 p, float y, float forward_d) {
	if(hb_center_on<.5 || hb_strength<.01 || forward_d<hb_beam.w*.813) {return 0.;}
	float horizontal=max(length(hb_beam.xz),.206);
	float slope=max(.28,hb_beam.y)/horizontal;
	vec2 dir=hb_beam.xz/horizontal*(1./2048.);
	vec2 uv=p*(1./2048.)+.5;
	float z=y+.96;
#ifdef HB_LITE
	// PF-182 弱显卡档：远处日影只取三点，近的一点管树和女儿墙，后两点管楼。
	float far_cut=hb_shadow_sample(uv+dir*7.,z+slope*7.,1.84)*.91;
	far_cut=max(far_cut,hb_shadow_sample(uv+dir*19.,z+slope*19.,2.8));
	far_cut=max(far_cut,hb_shadow_sample(uv+dir*46.,z+slope*46.,6.1));
	return far_cut*hb_strength*smoothstep(.814,1.013,forward_d/max(1.,hb_beam.w));
#endif
	// The first pair resolves trees and parapets. Long samples only need
	// to resolve the width of the station and major office blocks.
	float shadow=hb_shadow_sample(uv+dir*2.85,z+slope*2.85,1.46)*.83;
	shadow=max(shadow,hb_shadow_sample(uv+dir*7.,z+slope*7.,1.84)*.91);
	shadow=max(shadow,hb_shadow_sample(uv+dir*13.,z+slope*13.,2.1));
	shadow=max(shadow,hb_shadow_sample(uv+dir*22.,z+slope*22.,3.1));
	shadow=max(shadow,hb_shadow_sample(uv+dir*35.,z+slope*35.,4.7));
	shadow=max(shadow,hb_shadow_sample(uv+dir*52.,z+slope*52.,6.7));
	if(slope<1.61){
		shadow=max(shadow,hb_shadow_sample(uv+dir*75.,z+slope*75.,9.65)*.92);
		shadow=max(shadow,hb_shadow_sample(uv+dir*104.,z+slope*104.,12.85)*.87);
	}
	float mask=smoothstep(.814,1.013,forward_d/max(1.,hb_beam.w));
	return shadow*hb_strength*mask;
}
