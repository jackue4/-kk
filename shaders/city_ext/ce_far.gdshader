// 东岬观景塔。与晴湾远岸处于同一投影和水线上，飞行时塔脚始终落地。
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_always;
#include "res://shaders/city/hb_cap.gdshaderinc"
uniform bool srgb_in = true;
uniform vec3 haze_col = vec3(.665, .84, .985);
uniform float haze = 0.35;
uniform float dim = 1.0;
uniform float view_m=0.;
uniform float lantern=0.;
varying float height;
varying float distance_m;
void vertex() {
	height=VERTEX.y;
	distance_m=0.;
	if(view_m>0.) {
		vec3 ray=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz-CAMERA_POSITION_WORLD;
		distance_m=length(ray);
		float cut=view_m*.915;
		if(distance_m>cut) {
			float k=(cut+.070*view_m*(1.-cut/distance_m))/distance_m;
			VERTEX+=(ray*mat3(MODEL_MATRIX))*(k-1.);
		}
	}
}

void fragment() {
	float air=max(haze,1.-exp(-distance_m*.000139));
	vec3 finish=COLOR.rgb*dim;
	if(view_m>0.) {
		float gallery=(smoothstep(135.,135.8,height)-smoothstep(139.2,140.,height))+(smoothstep(246.,247.,height)-smoothstep(248.8,249.,height));
		finish=mix(finish,vec3(.36,.56,.74)*dim,gallery*.806);
		finish+=lantern*vec3(.968,.299,.081)*(.525+gallery*.88);
	}
	vec3 c=mix(finish,haze_col*vec3(.95,.985,1.),air);
	// 顶点色 a < 1 = 自发光（塔顶航空灯 / 夜里亮的部分），不吃 haze / dim
	c = mix(c, COLOR.rgb, 1.0 - COLOR.a);
	ALPHA = 1.0;      // 走半透明队列：排在 back_blur（电脑档的背景虚化，优先级最低）之后画，不然细塔架会被糊没
	ALBEDO = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	HB_CAP_GLOW
}
