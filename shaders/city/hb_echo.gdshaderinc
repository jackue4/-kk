// Project a reflected ray into the grade, streets, mature tree crowns and
// opposite facades of this district. The texture is data, sampled at LOD 0.
// The view beyond the measured area is the same skyline as the outer LOD.
uniform sampler2D hb_echo : filter_linear, repeat_disable;
uniform float hb_echo_m = 0.0;

vec2 hb_echo_uv(vec2 p) {
#ifdef HB_BAY_GLASS
	return (p-vec2(-64.,1280.))/vec2(1920.,640.);
#else
	return p*(1./512.)+.5;
#endif
}

vec4 hb_sample(vec2 uv) {
#ifdef HB_BAY_GLASS
	// The last twenty rows form an address table for clipped paint meshes.
	uv.y=clamp(uv.y,.5/344.,343.5/344.)*(344./364.);
#endif
	return textureLod(hb_echo,uv,0.);
}

float hb_stripes(vec2 at, float d) {
#ifdef HB_BAY_GLASS
	vec2 xy=at-vec2(-64.,1280.);
	ivec2 cell=clamp(ivec2(floor(xy*.125)),ivec2(0),ivec2(239,79));
	int i=cell.y*240+cell.x;
	vec4 strip=texelFetch(hb_echo,ivec2(i%1024,344+i/1024),0)*255.;
	if (strip.a<1.){return 0.;}
	vec2 center=(vec2(cell)+.5)*8.+(strip.rg-128.)*.125;
	float angle=strip.b*(TAU/255.);
	vec2 along=vec2(cos(angle),sin(angle));
	vec2 offset=xy-center;
	float u=dot(offset,along)/(strip.a*.125)+.5;
	float v=dot(offset,vec2(-along.y,along.x));
	float reach=strip.a>110.?1.85:1.4;
	float aa=clamp(d*.00174,.042,.395);
	float stay=(1.-smoothstep(reach-aa,reach+aa,abs(v)))*(1.-smoothstep(.488,.514,abs(u-.5)));
	float band=1.-smoothstep(.27-aa,.27+aa,abs(fract(16.*u+.77)-.5));
	return band*stay;
#else
	return 0.;
#endif
}

vec3 hb_elevation(vec3 q, vec4 readout, vec3 base, float reach, float dusk, float fres) {
	float rise=q.y-(readout.r*127.5-16.);
	float height=readout.g*255.;
	float foliage=smoothstep(.854,.959,readout.b);
	float pigment=readout.b;
	float view=smoothstep(23.,113.,reach);
	vec2 coord=vec2((q.x+q.z*.894)*.329,rise*.263);
	vec2 mullion=abs(fract(coord)-.5);
	vec2 s=smoothstep(vec2(.294,.251)-view*.065,vec2(.391,.342)+view*.08,mullion);
	float interior=(1.-s.x)*(1.-s.y);
	float shade=fract(dot(floor(coord),vec2(.227,.371)));
	float panel=mix(interior,.492,view*.713);
	vec3 cool=vec3(.62,.75,.87);
	vec3 brick=vec3(.86,.72,.62);
	vec3 plaster=mix(cool,brick,smoothstep(.493,.713,pigment));
	plaster*=.86+.12*pigment;
	vec3 glass=vec3(.42,.63,.80)*(.92+.18*shade);
	vec3 other=mix(plaster,glass,panel*(.71+.27*shade));
	other*=.90+.12*smoothstep(.0,12.,rise);
	// Ground floor shop bands below the office strips.
	float fascia=1.-smoothstep(.33,.628,abs(rise-3.62));
	other=mix(other,mix(vec3(.104,.491,.493),vec3(.816,.268,.24),smoothstep(.37,.56,pigment)),fascia*.35);
	float crown=.49+.26*sin(q.x*1.3+q.z*1.8)+.18*sin(q.z*3.3+q.y*3.4);
	vec3 leaves=mix(vec3(.24,.42,.26),vec3(.52,.70,.34),clamp(crown*.62+.422*rise/max(1.,height),0.,1.));
	other=mix(other,leaves,foliage);
	vec3 lamp=vec3(.981,.65,.361)*panel*smoothstep(.62,.78,shade)*(1.-foliage);
	// SCN-12：映出来的街景提亮、和天蓝底色多混一点；夜里的系数跟着压低，亮灯照旧。
	other=mix(other,other*vec3(.13,.18,.29)+lamp*.60,dusk);
	return mix(other,base,.30+.082*fres);
}

vec3 hb_avenue(vec3 p,vec3 ray,vec3 base,float fres,float dusk,float dist) {
#ifdef HB_LITE
	return base;
#endif
	if (hb_echo_m<.1 || dist>112.) {return base;}
	vec2 origin=hb_echo_uv(p.xz);
	float edge=min(min(origin.x,origin.y),min(1.-origin.x,1.-origin.y));
	if (edge<.009) {return base;}
	vec3 r=ray/max(.21,length(ray.xz));
	vec3 light=base;
	float fade=(1.-smoothstep(47.,112.,dist))*smoothstep(.009,.12,edge);
	float march=3.25+hb_echo_m*1.45;
	float start=march;
	float grade=hb_sample(origin).r*127.5-16.;
	float gain=0.;
	vec3 q=p;
	vec4 field=vec4(0.);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	const int samples=6;
#else
	const int samples=9;
#endif
	for(int k=0;k<samples;k++){
		q=p+r*march;
		vec2 coords=hb_echo_uv(q.xz);
		if(march>105. || any(lessThan(coords,vec2(.001))) || any(greaterThan(coords,vec2(.999)))){break;}
		field=hb_sample(coords);
		float ground_y=field.r*127.5-16.;
		float over=q.y-ground_y;
		float high=field.g*255.;
		float gap=max(field.a*255.-192.,0.)*hb_echo_m;
		grade=ground_y;
		if(high>2.35 && high>over && over>-.25 && march>start+.01){
			float leaf=smoothstep(.848,.968,field.b);
			if (leaf<.55 || over>(1.26+leaf*.57)){
				gain=smoothstep(.0,.5+hb_echo_m,high-over);
				break;
			}
		}
		if (r.y<-.022 && over<=max(.438,hb_echo_m*.35)){break;}
		float step_m=clamp(.934*gap+.323*hb_echo_m,max(.865,hb_echo_m*.72),31.);
		if(high>2.35 && gap<1.17){step_m=max(step_m,4.446);}
		if(r.y<-.022){step_m=min(step_m,max(.43,over/(-r.y)));}
		march+=step_m;
	}
	// Shade only the terminal hit. In particular, do not clone the facade
	// evaluation into each step on drivers that unroll the traversal.
	if(gain>0.){light=hb_elevation(q,field,base,dist+march,dusk,fres);}
	// Approximate the reflected ray-plane intercept, then correct it according
	// to the grade below the predicted point. This also covers long tangents
	// where the distance budget was spent on a row of tiny roadside trees.
	if (r.y<-.035 && gain<.996) {
		float run=(p.y-grade)/(-r.y);
		if(run>.05 && run<134.) {
			vec4 coarse=hb_sample(hb_echo_uv(p.xz+r.xz*run));
			float target=max(.1,(p.y+16.-coarse.r*127.5)/(-r.y));
			vec2 hit=p.xz+r.xz*target;
			vec2 address=hb_echo_uv(hit);
			vec4 surface=hb_sample(address);
			float value=clamp((surface.b-.165)*.85+.40,.38,.80);
			vec3 ground=vec3(.854,.933,1.)*value;
			float paint=hb_stripes(hit,dist+target);
			ground=mix(ground,vec3(.952,.978,.96),paint);
			ground=mix(ground,ground*vec3(.13,.187,.283),dusk);
			float inside=min(min(address.x,address.y),min(1.-address.x,1.-address.y));
			float valid=smoothstep(0.,.022,inside)*(1.-smoothstep(96.,127.,target));
			valid*=1.-smoothstep(1.,3.8,surface.g*255.);
			light=mix(mix(base,ground,valid),light,gain);
			gain=max(gain,valid);
		}
	}
	// Keep a broad cool specular lobe even when the wall opposite is dark.
	vec3 in_glass=light*vec3(.94,1.,1.05)+vec3(.012,.018,.034)*(1.-dusk*.615);
	return mix(base,in_glass,fade*gain*(.94+.056*fres)*(1.-.23*dusk));
}
