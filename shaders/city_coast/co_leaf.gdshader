// 树冠 / 草丛（CO-01）：一张张叶簇卡片在顶点着色器里朝镜头摊开，法线按树冠的球面给，明暗只有两块（受光 / 背光），边界跟着叶子走。
// 顶点同 co_surf：UV2.x ≥ 200 = 叶簇（边长 = UV2.x − 200 米，四个角都在中心点），否则是树干（纯色）。co_leaf 图集 4×2 格：R 明暗 G 花 A 形状
shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/city_life/cl_see.gdshaderinc"
uniform vec4 see_p = vec4(0.0, -9999.0, 0.0, 0.0);      // CL-02：主角胸口；树挡在镜头前时那一块变网点（w = 0 不管）
varying vec3 v_w;
#include "res://shaders/city_machi/mc_botany.gdshaderinc"
uniform sampler2D leaf : filter_linear_mipmap, repeat_disable;
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform float sway = 0.05;
uniform bool grove = false;
uniform float sakura = 0.0;        // 按位置取随机数，这么多比例的绿树换成樱花
uniform float fade_at = 0.0;       // > 0：离镜头这么远缩没（草丛）
varying vec4 v_c;
varying flat float v_l;
varying flat float v_h;
varying flat float bloom;
void vertex() {
	v_l = UV2.x;
	bloom = UV2.y<-.5 ? (UV.x>.49 ? 1. : .35) : 0.;
	v_c = COLOR;
	vec3 o = MODEL_MATRIX[3].xyz;
	hb_specimen = fract(dot(floor(o.xz*2.),vec2(.33717,.24973))+.3719);
	v_h = fract(sin(dot(floor(o.xz * 2.0), vec2(12.9898, 78.233))) * 43758.5453);
	if (v_l == 268.) {
		// 浜町坡地。四行图集，根部锁定在实地高程，沿街区传播风浪。
		float tip=1.-fract(UV.y*4.);
		float wind=TIME*2.12+dot(o.xz,vec2(.396,.681))+.142*v_h;
		VERTEX.z+=sway*tip*tip*(sin(wind)+.29*sin(1.679*wind));
		float gap=distance(o,CAMERA_POSITION_WORLD);
		float land=abs(o.y-CAMERA_POSITION_WORLD.y);
		float range=gap+min(29.7,land*.557)+v_h*6.6;
		float group=o.z-1024.+.238*(abs(o.x)-835.);
		group+=5.96*sin(.074*(abs(o.x)-835.)+.052*(o.z-1024.));
		// 后排露出花冠颜色。俯拍能分清色块，贴地保留茎叶。
		bloom=.5+.5*sin(group*.237+2.1+1.67*(v_h-.5));
		v_c.a=max(smoothstep(8.,68.,gap),smoothstep(3.,36.,land));
		VERTEX*=1.-smoothstep(.384*fade_at,fade_at,range);
	} else if (v_l > 260.) {
		// 花床两侧交叉排列，根部固定在地面。镜头转动时不翻面。
		VERTEX.z+=sway*(1.-fract(UV.y*2.))*sin(TIME*2.12+v_h*5.+VERTEX.x*1.31);
	} else if (v_l > 199.0) {
		float s = length(MODEL_MATRIX[0].xyz);
		vec2 q = fract(UV * vec2(4.0, 2.0)) - 0.5;
		float size = v_l - 200.0;
		if (UV2.y>21. && UV2.y<22.) {
			// 黑松枝盘远近档保持扁平冠幅。
			q.y*=UV2.y-21.;
		}
		if (grove) {
			float variant = min(floor(v_h*8.),7.);
			UV += vec2(mod(variant,4.)*.25,floor(variant*.25)*.5);
			v_c.rgb *= mix(vec3(.92,.97,.94),vec3(1.14,1.03,.90),v_h);
			size *= .94+.17*v_h;
		}
		if (bloom>0.) {
			float crown=smoothstep(3.17,6.26,VERTEX.y);
			VERTEX.xz*=mix(.869,1.113,hb_specimen);
			VERTEX.y+=crown*mix(-.36,.413,v_h);
			q.y*=mix(.846,1.024,crown);
			v_c.rgb*=mix(vec3(.834,.768,.839),vec3(1.04,1.017,.98),crown);
			if (bloom>.9) {v_c.rgb*=mix(vec3(.98,.858,.945),vec3(1.,1.069,1.048),v_h);}
		}
		if (fade_at > 0.0) { size *= clamp((fade_at - distance(o, CAMERA_POSITION_WORLD)) / (fade_at * 0.25), 0.0, 1.0); }
		vec2 wob = vec2(sin(TIME * 1.5 + o.x * 0.11 + VERTEX.y * 0.9 + VERTEX.x), cos(TIME * 1.15 + o.z * 0.09 + VERTEX.z)) * sway * (fade_at > 0.0 ? max(-q.y + 0.3, 0.0) : 1.0);
		vec3 up = fade_at > 0.0 ? vec3(0.0, 1.0, 0.0) : INV_VIEW_MATRIX[1].xyz;      // 草丛站直，树叶正对镜头
		vec3 d = INV_VIEW_MATRIX[0].xyz * (q.x * size + wob.x) - up * (q.y * size + wob.y * 0.5);
		VERTEX += (d * mat3(MODEL_MATRIX)) / s;
		if (sakura > 0.0 && v_h < sakura) {
			float k = smoothstep(0.50, 0.84, v_c.g);
			v_c.rgb = mix(vec3(0.94, 0.58, 0.72), vec3(1.0, 0.87, 0.92), k);
			UV.x += UV.x < 0.5 ? 0.5 : 0.0;
		}
	}
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (see_p.w > 0.0 && !IN_SHADOW_PASS) {
		float see = see_tube(v_w, CAMERA_POSITION_WORLD, see_p);
		if (see > 0.01 && see_cut(FRAGCOORD.xy, VIEWPORT_SIZE.y, see)) { discard; }
	}
	vec3 c = v_c.rgb;
	float tone = 0.5;
	if (v_l > 199.0) {
		bool painted=v_l>260.;
		vec4 t = (grove || painted) ? texture(leaf,UV) : hb_spray(UV,true,hb_specimen);
		vec2 ts = (grove || painted) ? vec2(textureSize(leaf, 0)) : vec2(2048.,1024.);      // 网页档没有 textureQueryLod，自己按导数算
		vec2 dx = dFdx(UV) * ts;
		vec2 dy = dFdy(UV) * ts;
		float lod = 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-4));
		if (t.a * (1.0 + max(lod, 0.0) * 0.28) < 0.42) { discard; }
		tone = t.r;
		c *= grove ? mix(.78,1.18,tone) : mix(.74,1.12,tone);      // SCN-12：叶簇明暗收窄，暗叶不发黑
		c.r += 0.05 * smoothstep(0.6, 1.0, tone);
		if (painted) {
			c=v_c.rgb*t.rgb*1.123;
			if(v_l==268.) {
				vec3 tip=v_w.x>0.?mix(vec3(.42,.63,.90),vec3(.66,.85,.97),bloom):      // SCN-12：浅天蓝 / 浅紫，暗花不再发藏青
					mix(vec3(.58,.45,.80),vec3(.83,.68,.91),bloom);
				tip=mix(tip,vec3(.918,.916,.981),.49*smoothstep(.78,.996,bloom));
				// SCN-12：花冠 / 茎叶各两块干净的颜色。远处并成花色，近处白花照旧。
				float lum=dot(t.rgb,vec3(.3,.6,.1));
				float white=smoothstep(.66,.84,min(t.r,t.g));
				float petal=max(smoothstep(-.02,.10,t.b-t.g),white);
				float lit=smoothstep(.14,.60,lum);
				vec3 crown=mix(tip*mix(.90,1.05,lit),vec3(.93,.94,.97),.8*white);
				c=mix(mix(vec3(.41,.62,.29),vec3(.60,.79,.37),lit),crown,petal);
				c=mix(c,tip*mix(.95,1.03,lit),.80*v_c.a);
			}
		} else if (bloom>.9) {
			c*=mix(vec3(.704,.671,.747),vec3(1.036,1.019,1.017),smoothstep(.23,.742,t.r));
			c=mix(c,vec3(.752,.234,.301),smoothstep(.28,.793,t.g)*.372);
		} else if (!grove && t.g > 0.5) { c = v_h < 0.4 ? vec3(1.0, 0.95, 0.98) : (v_h < 0.7 ? vec3(1.0, 0.82, 0.36) : vec3(1.0, 0.62, 0.74)); }
	}
	if (v_l < 199. && !grove) { c=hb_trunk(c,v_w,hb_specimen); }
	if (v_l == 268.) {
		// SCN-12：花丛法线一律朝天，整片受光一致；快侧成一条线的卡片不画，免得拉出深色长刺。
		vec3 face=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
		if (abs(dot(face,VIEW))<.17) { discard; }
		NORMAL=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz);
	} else if (!FRONT_FACING && v_l > 199.0) { NORMAL = -NORMAL; }
	ALBEDO = (srgb_in ? pow(clamp(c, vec3(0.0), vec3(1.0)), vec3(2.2)) : clamp(c, vec3(0.0), vec3(1.0))) * alb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	HB_CAP
}
void light() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 lc = LIGHT_COLOR / (PI * PI);
#else
	vec3 lc = LIGHT_COLOR / PI;
#endif
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += lc * mix(vec3(0.27, 0.22, 0.16), vec3(1.0), smoothstep(0.02, 0.20, ndl + 0.12));      // 背光面透一点暖光：粉树的暗面还是粉的，不发紫
	} else {
		DIFFUSE_LIGHT += lc * ATTENUATION * clamp(ndl * 0.5 + 0.5, 0.0, 1.0) * 0.45;
	}
}
