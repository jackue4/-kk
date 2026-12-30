// SCN-05 涩谷专用。让砖、陶瓷和清漆在同一主光侧有不同的反光。
// 兼容渲染器的灯色和上一版城市材质按同一口径换算，不动角色或其它地图。
#ifdef HB_REACH
// Fragment-to-light value. Avoid dimming the skylight and shop emissions.
varying float hb_solar_cut;
#endif
#ifndef CEL_CAST
#define CEL_CAST 1.0
#endif
#ifndef CEL_CUT
#define CEL_CUT 0.055
#endif
#ifdef CEL_BAND
uniform float cel_band = 0.0;
#endif
#ifdef HB_TINTED
uniform float cel_soft = 0.0;
uniform float cel_spec = 0.0;
uniform float cel_rim = 0.0;
#endif
vec3 cel_pop(vec3 c,float lift,float saturation) {
	c=pow(max(c,vec3(.0)),vec3(1.-.5*lift));
	return max(vec3(0.),mix(vec3(dot(c,vec3(.2126,.7152,.0722))),c,saturation));
}
void light() {
#ifdef HB_LITE
	// PF-182 弱显卡档：两段受光照旧，全部半精度。材质不取粗糙度，原式里的反光项恒为零，省掉。
	mediump vec3 lite_flux = LIGHT_COLOR * (1. / (PI * PI));
	mediump float lite_l = dot(NORMAL, LIGHT);
	mediump float lite_att = ATTENUATION;
	if(LIGHT_IS_DIRECTIONAL) {
		mediump float lite_cast = mix(1., mix(lite_att, smoothstep(.13, .90, lite_att), .54), CEL_CAST);
#ifdef HB_REACH
		lite_cast = min(lite_cast, 1. - hb_solar_cut);
#endif
		mediump float lite_band = .70 + .18 * smoothstep(.18, .39, lite_l) + .134 * smoothstep(.57, .79, lite_l);
		mediump float lite_shade = lite_cast * smoothstep(CEL_CUT - .067, CEL_CUT + .072, lite_l);
#ifdef HB_TINTED
		lite_shade = mix(lite_shade, lite_cast * smoothstep(-cel_soft, .13 + cel_soft, lite_l), .33);
		lite_band += smoothstep(.67, .924, 1. - clamp(dot(NORMAL, VIEW), 0., 1.)) * cel_rim * .46;
		if(cel_spec > .0) {SPECULAR_LIGHT += lite_flux * (lite_shade * cel_spec * .46 * smoothstep(.95, .985, dot(NORMAL, normalize(LIGHT + VIEW))));}
#endif
		DIFFUSE_LIGHT += lite_flux * (lite_band * lite_shade);
	} else {
		DIFFUSE_LIGHT += lite_flux * ((.21 + .30 * max(.0, lite_l)) * lite_att);
	}
#else
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 flux = LIGHT_COLOR/(PI*PI);
#else
	vec3 flux = LIGHT_COLOR/PI;
#endif
	float dot_l=dot(NORMAL,LIGHT);
	if(LIGHT_IS_DIRECTIONAL) {
		float cast=mix(1.,mix(ATTENUATION,smoothstep(.13,.90,ATTENUATION),.54),CEL_CAST);
		#ifdef HB_REACH
		cast=min(cast,clamp(1.-hb_solar_cut,0.,1.));      // SCN-13：边上外推出来的值会大过 1，灯光变负
		#endif
		// 大面保持平整，切线空间材质只轻微扰动亮部，不让砖缝处出现纯黑盐粒。
		// SCN-12：侧着受光的墙从六成提到八成多，亮面干净；最亮一档 1.014 不变。
		float hb_diffuse_band=.70+.18*smoothstep(.18,.39,dot_l)+.134*smoothstep(.57,.79,dot_l);
		float bevel=smoothstep(CEL_CUT-.067,CEL_CUT+.072,dot_l);
#ifdef CEL_BAND
		hb_diffuse_band=mix(mix(.73,1.018,clamp(dot_l,0.,1.)),hb_diffuse_band,.65+.35*cel_band);
#endif
		float shade=cast*bevel;
#ifdef HB_TINTED
		shade=mix(shade,cast*smoothstep(-cel_soft,.13+cel_soft,dot_l),.33);
		float rim=1.-clamp(dot(NORMAL,VIEW),0.,1.);
		hb_diffuse_band+=smoothstep(.67,.924,rim)*cel_rim*.46;
		if(cel_spec>.0) {SPECULAR_LIGHT+=flux*shade*cel_spec*.46*smoothstep(.95,.985,dot(NORMAL,normalize(LIGHT+VIEW)));}
#endif
		DIFFUSE_LIGHT+=flux*hb_diffuse_band*shade;
		float sheen=1.-smoothstep(.16,.825,ROUGHNESS);
		if(sheen>.006) {
			float halfdot=clamp(dot(NORMAL,normalize(LIGHT+VIEW)),0.,1.);
			float glint=smoothstep(.929+.041*sheen,.995,halfdot)*.067
					   +smoothstep(.978+.013*sheen,.998,halfdot)*(.081+.21*sheen);
			float edge=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
			SPECULAR_LIGHT+=flux*sheen*shade*(glint+.048*edge);
		}
	} else {
		DIFFUSE_LIGHT+=flux*(.21+.30*max(.0,dot_l))*ATTENUATION;
	}
#endif
}
