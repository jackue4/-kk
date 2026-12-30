shader_type spatial;
render_mode depth_draw_opaque,cull_back,specular_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
#define CEL_BAND
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform sampler2D market:filter_linear_mipmap_anisotropic,repeat_disable;
varying vec3 paint;
varying vec2 coords;
varying flat float atlas_id;

void vertex() {
	vec3 dims=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	if(abs(NORMAL.y)>.5) {
		coords=(VERTEX.xz+.5)*max(vec2(1.),round(dims.xz/1.78));
		atlas_id=min(dims.x,dims.z)>4.2?6.:0.;
	} else {
		float w=abs(NORMAL.x)>.5?dims.z:dims.x;
		float u=abs(NORMAL.x)>.5?(-VERTEX.z*sign(NORMAL.x)):(VERTEX.x*sign(NORMAL.z));
		bool door=dims.y>2.7 && w<4.6 && NORMAL.z>.5;
		coords=vec2((u+.5)*(door?1.:max(1.,round(w/dims.y))),.5-VERTEX.y);
		atlas_id=door?2.:(w>5.3?7.:1.);
	}
	paint=mix(COLOR.rgb,vec3(1.),.54);
}

void fragment(){
	vec2 p=vec2(128.*atlas_id,896.)+vec2(2.)+fract(coords)*124.;
	vec3 c=textureGrad(market,p/1024.,dFdx(coords)*.1211,dFdy(coords)*.1211).rgb*paint;
	c*=mix(.70,1.,1.-smoothstep(.86,.998,coords.y));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO=c;
#else
	ALBEDO=pow(c,vec3(2.2));
#endif
	ROUGHNESS=.71;
	HB_CAP
}
