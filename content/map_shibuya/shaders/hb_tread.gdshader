shader_type spatial;
// 车胎贴地处略深，底盘下方柔和，车厢离地、被掀飞时不留印。
// 每个实例已按车型长宽与道路方向对齐。没有阴影贴图和场景拷贝。
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_back, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
varying flat float strength;
uniform bool lite=false;
uniform bool walker=false;
uniform bool street=false;
varying flat vec4 footprint;

void vertex(){
	float d=length(MODEL_MATRIX[3].xyz-CAMERA_POSITION_WORLD);
	footprint=INSTANCE_CUSTOM;
	strength=walker ? (1.-smoothstep(22.,34.,d))*(lite?.57:.46)
			: (1.-smoothstep(lite?39.:46.,lite?60.:84.,d))*(lite?.65:.41);
	if(street) strength=(1.-smoothstep(24.,35.,d))*(lite?.715:.46)*footprint.w;
}

void fragment(){
	vec2 xy=abs(UV*2.-1.);
	if(street){
		bool tree=footprint.z>1.5;
		vec2 xz=(UV*2.-1.)*(footprint.xy+(tree?2.35:.62));
		vec2 q=abs(xz)-footprint.xy;
		float edge=footprint.z<.5 ? length(max(q,vec2(0)))+min(max(q.x,q.y),0.) : length(xz)-footprint.x;
		float bed=1.-smoothstep(-.061,.116,edge);
		float weight=.575*bed+.331*(1.-smoothstep(-.011,.531,edge));
		if(tree){
			// 半透的树荫分开为几块，保留地砖纹理。主光的方向阴影由 PC 阴影贴图负责。
			float a=sin(dot(xz,vec2(6.31,2.9))) * sin(dot(xz,vec2(-4.02,5.2)));
			float b=sin(dot(xz,vec2(-9.4,12.1))+.83)*sin(dot(xz,vec2(11.,5.3))+.57);
			float canopy=1.-smoothstep(.32,2.27,length(xz)+a*.23+b*.11);
			weight+=canopy*(.24+.081*a+.055*b);
		}
		ALBEDO=vec3(.018,.032,.073);
		ALPHA=min(.82,strength*weight);
	}else if(walker){
		float pool=1.-smoothstep(.095,1.,length(xy));
		vec2 toe=(xy-vec2(.177,.065))*vec2(.96,.73);
		float heel=1.-smoothstep(.048,.35,length(toe));
		ALBEDO=vec3(.015,.023,.039);
		ALPHA=strength*(.735*pool+.483*heel);
	}else{
		vec2 body=(xy-vec2(.454,.516))*vec2(1.,1.24);
		float core=length(max(body,vec2(.0)))+min(max(body.x,body.y),.0);
		float pool=1.-smoothstep(.019,.457,core);
		vec2 axis=(xy-vec2(.625,.504))*vec2(.92,1.64);
		float contact=1.-smoothstep(.038,.238,length(axis));
		ALBEDO=vec3(.017,.021,.042);
		ALPHA=min(.76,strength*(.87*pool+.58*contact));
	}
	HB_CAP_GLOW
}
