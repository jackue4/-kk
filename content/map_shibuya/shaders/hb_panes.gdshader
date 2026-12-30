shader_type spatial;
// One transparent surface per train batch. Real cabin geometry provides the depth.
// No screen copy. Pane reflections track the direction of view and cloud lighting.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/city_harbor/cloud_chart.gdshaderinc"
uniform sampler2DArray folio : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D air : filter_linear_mipmap, repeat_enable;
uniform float night = 0.;
uniform float rain = 0.;
uniform vec3 haze = vec3(.665,.84,.985);
varying vec3 world_p;
varying vec3 wn;
varying flat vec2 slide;

void vertex(){
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	float outside=1.-step(.5,abs(step(1.,UV2.y)-INSTANCE_CUSTOM.g));
	slide=vec2(step(137.5,UV2.x),INSTANCE_CUSTOM.r*outside);
}

void fragment(){
	vec2 dx=dFdx(UV);
	vec2 dy=dFdy(UV);
	vec2 uv=UV;
	if(slide.x>.5) {
		float gap=.488*slide.y;
		uv.x+=UV.x<.5 ? gap:-gap;
		float window=textureGrad(folio,vec3(uv,61.),dx,dy).a;
		if(abs(UV.x-.5)<gap || window<.49){discard;}
		uv=vec2(fract(uv.x*2.),uv.y);
	}
	vec3 ray=normalize(world_p-CAMERA_POSITION_WORLD);
	vec3 n=normalize(wn);
	vec3 refl=reflect(ray,n);
	float rim=pow(clamp(1.-abs(dot(ray,n)),0.,1.),2.);
	vec3 cloud=textureLod(air,hb_cloud_chart(refl),1.85).rgb;
	float field=smoothstep(-.09,.365,refl.y);
	vec3 daylight=mix(vec3(.44,.60,.74),mix(haze,vec3(.30,.60,.90),.69),field);
	daylight=mix(daylight,vec3(.90,.95,1.),cloud.r*.48*field);
	float gleam=dot(ray,cross(n,vec3(0.,1.,0.)))*.32;
	float strip=abs(uv.y+.093*gleam-.128);
	float rail=1.-smoothstep(.014,.042,strip);
	vec3 reflection=mix(daylight,vec3(.079,.163,.228),night)+vec3(.245,.265,.257)*rail;
	float tint=clamp(.32+rim*.62+.14*rain+.132*rail,.0,.865);
	if(!FRONT_FACING){
		tint=.34;
		reflection=mix(vec3(.30,.46,.60),vec3(.087,.159,.223),night);
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO=reflection;
#else
	ALBEDO=pow(reflection,vec3(2.2));
#endif
	ALPHA=tint*(1.-night*.38);
	HB_CAP_GLOW
}
