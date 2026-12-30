// 涩谷城市生活（CL-01）· 街上的小件和车：和 co_surf 同一套贴图层，多三样 ——
// 每份实例可以换图案 / 换色（INSTANCE_CUSTOM：x y = 贴图偏移，z w = 打包的颜色）、离镜头远了自己缩没（省得整块突然消失）、迷你小道具的图集。
// SEE = 看穿版（cl_prop_see）：SEE_WHOLE 整件变网点（车，INSTANCE_CUSTOM.x 里带着几成），否则只有挡住主角的那一块变
// 顶点：COLOR = 颜色（a < 1 = 自发光份额）、UV2.x 层号：−1 纯色、−2 纯色 × 染色、0–19 表面贴图、31 黄黑警示、100 分区招牌、101 cl_tags、102 海岸招牌、103 杂货、104 载具（战机、气球）
// SCN-06：−3 漆、−4 固定色、−5 玻璃、−6 轮辋、−7 金属。UV.xy + UV2.y 存未被停车实例染过的原色，轮辋改存局部圆坐标和辐条数。−8 印花、−9 车厢、−10 制动灯。
// 行驶车复用 k.xy 存稳定编号和轮胎滚过的圈数。y 的负号只表示刹车，k.x 的高位留给看穿。
#define CEL_SOFT 0.0
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
#include "res://shaders/city/hb_fit.gdshaderinc"
#include "res://shaders/city/hb_center.gdshaderinc"
#include "res://shaders/city_life/cl_drive.gdshaderinc"
#ifdef SEE
#include "res://shaders/city_life/cl_see.gdshaderinc"
uniform vec4 see_p = vec4(0.0, -9999.0, 0.0, 0.0);      // 主角胸口，w = 开几成
uniform float see_w = 0.0;      // 楼正透着几成
varying vec3 v_w;
varying flat float v_see;
#endif
uniform sampler2DArray surf : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D signs : filter_linear_mipmap_anisotropic;
uniform sampler2D tags : filter_linear_mipmap_anisotropic;
uniform sampler2D signs2 : filter_linear_mipmap_anisotropic;
uniform sampler2D cargo : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D spoke : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D hb_goods : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool srgb_in = true;
uniform float glow = 1.0;
uniform float alb = 1.0;
uniform vec3 eye = vec3(0.0);
uniform float fade_r = 0.0;        // 0 = 不缩
varying flat float v_l;
varying vec3 fixture;
varying vec4 v_c;
void vertex() {
	fixture=VERTEX;
	v_l = UV2.x;
	v_c = COLOR;
	vec4 k = INSTANCE_CUSTOM;
#ifdef SEE
	v_see = floor(k.x * 0.5) / 20.0;
	k.x = mod(k.x, 2.0);
#endif
	if (v_l < -2.5 && v_l > -10.5) {
		v_c.rgb = vec3(UV, UV2.y);
		float moving=step(1.,abs(k.y));
		if(v_l< -9.5){
			v_c.a=k.y<-.99 ? -.75 : max(v_c.a,.519);
		} else if(v_l< -8.5){
			v_c.rgb=vec3(moving,0.,0.);
		} else if(v_l< -7.5){
			float fixed_id=dot(floor(MODEL_MATRIX[3].xz*1.45),vec2(1.,7.));
			float id=moving>.5 ? floor(k.x*32.+.5) : abs(fixed_id);
			UV=motor_uv(UV,UV2.y,id);
			if((abs(UV2.y-12.)<.5 || UV2.y>18.5) && k.y<-.99){v_c.a=-.78;}
			v_c.rgb=vec3(1.);
		} else if(abs(v_l+6.)<.5){
			float t=moving*fract(abs(k.y))*TAU;
			v_c.rgb=vec3(cos(t),sin(t),0.);
		} else if (v_l > -3.5) {
			vec3 paint = COLOR.rgb;
			if (k.w > 0.5) {
				float g = mod(k.z, 32.0);
				paint = vec3((k.z - g) / 32.0, g, k.w - 1.0) / 31.0;
			}
			v_c.rgb *= mix(paint, vec3(0.35, 0.48, 0.64), 0.09);
		}
	} else if ((v_l > 100.5 && v_l < 101.5) || (v_l>103.5 && v_l<104.5) || abs(v_l-106.)<.5) {
		UV += k.xy;
	} else if (abs(v_l-114.)<.5) {
		// 海岸站牌只在沿海使用，其余换成通学及自行车提示。
		vec2 hub=MODEL_MATRIX[3].xz;
		float a=step(.5,fract(floor(abs(hub.x*.079+hub.y*.029))*.618));
		UV.x+=.25*(hub.y>931. && hub.y<1190. ? 1. : a*2.);
	} else if ((v_l < -1.5 || abs(v_l-113.)<.5 || abs(v_l-115.)<.5) && k.w > 0.5) {
		float g = mod(k.z, 32.0);
		v_c.rgb *= vec3((k.z - g) / 32.0, g, k.w - 1.0) / 31.0;
	}
	if (fade_r > 0.0) {
		VERTEX *= 1.0 - smoothstep(fade_r * 0.86, fade_r, distance(MODEL_MATRIX[3].xz, eye.xz));
	}
#ifdef SEE
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#endif
}
// 车窗和烤漆只在近处取同一张静态楼高与橱窗光图。背阴侧保留颜色，暗部
// 反光不跟着本车移动。用三次定距取样，不在兼容渲染器读屏。
uniform sampler2D bay_light : filter_linear_mipmap, repeat_disable;
vec3 car_env(vec3 p,vec3 ray,vec3 origin,float edge,float night,float dist){
	if(dist>82. || hb_center_on<.5) {return origin;}
	if (p.z<1080.) {return hb_mirror(p,ray,origin,edge,night,dist);}
	vec3 start=ray*16./max(.45,length(ray.xz));
	vec3 b=p+start;
	vec3 c=b+start*1.7;
	vec2 scale=vec2(1./1920.,1./640.);
	vec4 first=textureLod(bay_light,(b.xz-vec2(-64.,1280.))*scale,.0);
	vec4 last=textureLod(bay_light,(c.xz-vec2(-64.,1280.))*scale,.0);
	vec2 hit=smoothstep(vec2(-1.7),vec2(1.7),vec2(first.a,last.a)*210.-vec2(b.y,c.y));
	vec3 q=mix(c,b,hit.x);
	vec4 block=mix(last,first,hit.x);
	float pane=step(.69,fract(q.y*.273))*step(.16,fract((q.x+q.z)*.38));
	vec3 wall=vec3(.44,.58,.73)*(.97+pane*.16-block.r*.12);      // SCN-12：车窗映的楼也是天蓝，和市中心一致
	wall=mix(wall,wall*vec3(.145,.175,.255)+block.g*vec3(.29,.17,.09)+block.b*vec3(.047,.16,.241),night);
	return mix(origin,wall,max(hit.x,hit.y));
}

void fragment() {
#ifdef SEE
	float see = max(v_see, max(see_tube(v_w, CAMERA_POSITION_WORLD, see_p), see_wide(v_w, CAMERA_POSITION_WORLD, see_p, see_w * see_p.w)));
	if (!IN_SHADOW_PASS && see > 0.01 && see_cut(FRAGCOORD.xy, VIEWPORT_SIZE.y, see_edge(see, abs(dot(NORMAL, VIEW))))) { discard; }
#endif
	// 纹理随车辆的局部轴移动。以世界坐标投影会让车漆在行驶时游动。
	HbFace finish=hb_face(fixture,NORMAL,transpose(mat3(MODEL_MATRIX))*mat3(INV_VIEW_MATRIX),length(VERTEX));
	vec3 px_fit=dFdx(VERTEX),py_fit=dFdy(VERTEX);
	vec2 ux_fit=dFdx(UV),uy_fit=dFdy(UV);
	vec3 c = v_c.rgb;
	float clearcoat=.0;
	float projector=.0;
	if(v_l<-.5 && v_l> -7.5 && abs(v_l+6.)>.5 && v_c.a>.91) {
		int material=v_l< -6.5 ? 54 : (v_l< -4.5 ? 48 : hb_enamel(c));
		hb_dress(finish,c,material,1.4,.014,v_l< -2.5?.245:.80);
		if(v_l< -2.5) {finish.grit=v_l< -6.5?.34 : (v_l< -4.5?.18:.271);}
	}
	if(v_l>114.5) {
		bool shell=v_l<115.5;
		hb_dress(finish,c,shell?hb_enamel(c):54,.993,.005,.632);
		vec3 normal=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		vec3 bounced=reflect(mat3(INV_VIEW_MATRIX)*(-VIEW),normal);
		float sky=smoothstep(-.27,.135,bounced.y);
		float rim=pow(1.-clamp(dot(VIEW,NORMAL),0.,1.),3.);
		vec3 bounce=mix(vec3(.36,.40,.47),vec3(.70,.84,.96),sky);
		c=mix(c,bounce,shell ? .114+rim*.331 : .204+rim*.194);
		c+=vec3(.185,.171,.148)*(1.-smoothstep(.008,.092,abs(bounced.y-.322)));
		finish.grit=shell?.203:.272;
		finish.alloy=shell?.37:.691;
	} else if(v_l>108.5) {
		vec4 metal=textureGrad(spoke,UV,ux_fit,uy_fit);
		if(abs(v_l-113.)<.5) {
			if(metal.r<.258) { discard; }
			c=mix(vec3(.941,.909,.846),c,metal.a)*metal.rgb;
			hb_dress(finish,c,47,1.033,.018,.511);
		} else {
			if(v_l>109.5 && v_l<112.5 && metal.a<(v_l>111.5?.266:.438)) {discard;}
			c*=metal.rgb;
			finish.grit=v_l>109.5 ? .322:.591;
			finish.alloy=v_l>109.5 ? .29:.09;
		}
	} else if (v_l>104.5) {
		vec4 goods=textureGrad(hb_goods,UV,ux_fit,uy_fit);
		if(abs(v_l-107.)<.5){
			if(goods.a<.46) { discard; }
			finish.grit=.732;
		} else {
			finish.grit=v_l>107.5?.261:.49;
		}
		c*=goods.rgb;
	} else if (v_l > 103.5) {
		c *= textureGrad(cargo, UV, ux_fit, uy_fit).rgb;
		finish.grit = UV.y > .5 && UV.x > .25 ? .62 : .29;
		finish.alloy = finish.grit > .5 ? .08 : .68;
	} else if (v_l > 102.5) {
		// 原 4 × 4 格的前九件道具折到同一张表的空格里。UV 两轴同比缩放。
		vec2 local = UV*4.;
		float ix = dot(floor(local),vec2(1.,4.));
		vec2 tile = ix < 8. ? vec2(ix,6.) : vec2(6.,4.);
		c *= textureGrad(cargo,(tile+fract(local))*.125,.5*ux_fit,.5*uy_fit).rgb;
	} else if (v_l > 101.5) {
		c *= texture(signs2, UV).rgb;
	} else if (v_l > 100.5) {
		c *= texture(tags, UV).rgb;
	} else if (v_l > 99.0) {
		c *= texture(signs, UV).rgb;
	} else if (v_l > 30.5) {
		c = mix(vec3(0.98, 0.78, 0.12), vec3(0.14, 0.14, 0.17), step(0.5, fract((UV.x + UV.y) * 1.4)));
	} else if (v_l > -0.5) {
		int slot=int(v_l+.5);
		c*=textureGrad(surf,vec3(UV,float(slot)),ux_fit,uy_fit).rgb;
		hb_fit(finish,slot,NORMAL,px_fit,py_fit,UV,ux_fit,uy_fit);
	} else if (v_l < -2.5) {
		float night=clamp((glow-.35)*1.53846,.0,1.);
		float pixel=max(length(ux_fit),length(uy_fit));
		if(v_l < -11.5) {
			hb_dress(finish,c,12,.93,.213,.916);
			finish.grit=.441;
			finish.alloy=.07;
		} else if(v_l < -10.5) {
			// 街角铸铜。表面斑驳和触摸过的脊线随实体变化，凹处青绿已烘入顶点。
			hb_dress(finish,c,54,1.59,.091,.88);
			vec3 ray=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
			float rim=1.-max(dot(NORMAL,VIEW),0.);
			float shine=smoothstep(.08,.71,ray.y);
			c+=mix(vec3(.086,.051,.035),vec3(.167,.186,.227),shine)*
				(.46+rim*rim)*mix(1.,.27,night);
			finish.alloy=.76;
			finish.grit=.31;
		} else if(v_l < -9.5) {
			c*=v_c.a<0. ? vec3(1.242,.648,.771) : vec3(.796+.203*night,.818,.728);
			finish.grit=.194;
		} else if(v_l< -7.5 && v_l> -8.5) {
			c=textureGrad(motor,UV,ux_fit,uy_fit).rgb;
			if(UV2.y<1.5 && finish.distance_m<37.){
				float ridge=abs(fract(fixture.z*11.7)-.5);
				c*=1.-.116*smoothstep(.36,.47,ridge)*(1.-smoothstep(8.,37.,finish.distance_m));
			}
			if(v_c.a<0.){c*=vec3(1.434,.684,.591);}
			finish.grit=UV2.y<5.5?.413:.316;
			if(UV2.y>14.5||abs(UV2.y-6.)<.45){
				float edge=1.-clamp(dot(NORMAL,VIEW),.0,1.);
				c+=vec3(.133,.189,.235)*edge*edge*(1.-night*.781);
				finish.grit=.213;
				clearcoat=.317;
				// Only the bright elements of the front cluster project light.
				// The smoked bezel, trim and body remain at ambient exposure.
				if(UV2.y<18.5) {
					projector=night*smoothstep(.498,.866,min(c.g,c.b))*.96;
				}
			}
		} else if (v_l < -5.5 && v_l > -6.5) {
			c = motor_wheel(UV,v_c.rg,UV2.y,pixel);
			finish.grit=length(UV)<.69?.299:.81;
		} else if (v_l > -3.875 || v_l < -4.5) {
			// 平滑的天空色明暗带。只算车漆、玻璃、铝合金，不读屏幕或环境贴图。
			vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
			float sky = ray.y;
			float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			float gloss = v_l < -6.5 ? 0.42 : (v_l < -4.5 ? 0.38 : 0.21);
			float band = smoothstep(-0.025, 0.13, sky);
			// 近地暗、天际线暖、天顶偏蓝。横斜的宽高光随相机转动，阴影仍由城市主光决定。
			float line = sky + dot(ray.xz, vec2(0.26, -0.13));
			float streak = smoothstep(0.24, 0.32, line) * (1.0 - smoothstep(0.36, 0.54, line));
			vec3 horizon = mix(vec3(0.98, 0.94, 0.87), vec3(0.52, 0.77, 1.0), smoothstep(0.06, 0.76, sky));
			horizon*=mix(vec3(1.),vec3(.263,.332,.48),night);
			vec3 pos=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
			float d=length(VERTEX);
			vec3 city=car_env(pos,ray,horizon,edge,night,d);
			horizon=mix(horizon,city,1.-smoothstep(54.,82.,d));
			// 烤漆上连续的亮边、玻璃下部的仪表台阴影与低处轮拱遮蔽。
			float shell=step(-3.875,v_l);
			float glass=max(step(-5.5,v_l)*(1.-shell),1.-step(-8.5,v_l));
			float seal=.0;
			if(v_l< -8.5) {
				vec3 view_l=transpose(mat3(MODEL_MATRIX))*mat3(INV_VIEW_MATRIX)*VIEW;
				c=motor_cabin(UV2.y,UV,normalize(view_l),ray,night,pixel,d,v_c.r);
				vec2 margin=abs(UV-.5);
				seal=smoothstep(.431,.469,max(margin.x,margin.y));
				gloss=.365*(1.-.836*seal);
			}
			float fr=edge*edge;
			float lift=smoothstep(.24,1.31,fixture.y);
			float silhouette=mix(.124,1.,band);
			float polished=gloss*(silhouette*(.735+glass*.27)+fr*.69);
			c=mix(c,horizon,clamp(polished,.0,.74));
			c+=vec3(.87,.95,1.)*(gloss*(.389*streak+.335*fr))*(1.-night*.66);
			c*=.811+.189*lift;
			c*=1.-.426*seal;
			if(v_l< -8.5 && UV2.y>3.5 && UV2.y<4.5){c+=vec3(.178,.136,.074)*night*(1.-seal);}
			c+=vec3(.58,.709,.921)*shell*streak*fr*.21;
			// Clearcoat and glass respond to the sun separately from painted
			// reflections. Avoid adding a direct glint over the black seals.
			clearcoat=mix(.237,.338,glass)*(1.-seal);
			finish.grit=mix(finish.grit,.184,glass);
			finish.grit=mix(finish.grit,.235,shell);
			finish.alloy=max(finish.alloy,.34*shell+.17*glass);
		}
	}
#ifdef SEE
	c = mix(c, vec3(0.70, 0.97, 0.95), 0.62 * see);
#endif
	c = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
	float e = v_c.a<-.1 ? 1.943 : (v_c.a < 0.08 ? 1.15 : (1.0 - v_c.a) * glow);
	if(v_l< -8.5 && v_l> -9.5 && UV2.y>3.5 && UV2.y<4.5){e=.503*glow;}
	ALBEDO = c * alb * (1.0 - min(e, 1.0) * 0.6);
	EMISSION = c * (e+projector*2.04);
#ifdef SEE
	EMISSION += c * 0.35 * see;      // 在影子里也看得出那片小点
#endif
	NORMAL=hb_polish(NORMAL,finish);
	ROUGHNESS = finish.grit;
	METALLIC = finish.alloy*.32;
	SPECULAR = v_l< -10.5 ? .384 : clearcoat;
	HB_CAP
}
