// 樱丘春日样段的分层树冠，基于 MC-01 的树叶：co_leaf 的升级版（同一种顶点约定，图集同样 4×2 格）。一张张叶簇卡片朝镜头摊开：
//   · 每张卡自己鼓成一个小圆团（puff），明暗边界跟着花叶走（edge_k），不再是一张卡一个亮度；
//   · 吃投影（楼影、别的花团压下来的影），所以树冠里有深浅层次；shade_min = 影子里还留几成主光（透光）；
//   · 暗面颜色走 dark_col（樱花偏紫、绿叶偏蓝绿，按顶点色的红绿自动挑），逆着太阳看薄处透亮（trans_k）。
//   · flow：图集里「上 = 枝梢朝外」，每张卡转到离开树冠 / 花团中心的方向，所以轮廓是一簇簇往外刺的小枝，不是圆球。
// 顶点：UV2.x ≥ 200 = 叶簇（边长 = UV2.x − 200 米，四个角都在中心点）；
//       UV2.x = 200 整（边长 0）= 固定的叶片面：位置、UV 按模型里的来，不朝镜头转（贴墙藤、实体弯叶）；UV.x < 0 = 不取贴图的纯色叶片；
//       UV2.x < 200 = 枝干（纯色）。COLOR.a < 0.5 = 站直不转（草）。图集：R 明暗、G > 0.5 野花（R 低 = 黄花心）、B > 0.5 细枝、A 形状
shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/city_life/cl_see.gdshaderinc"
uniform vec4 see_p = vec4(0.0, -9999.0, 0.0, 0.0);      // 主角胸口；树挡在镜头前时那一块变网点（w = 0 不管）
#include "res://shaders/city_machi/mc_botany.gdshaderinc"
uniform bool srgb_in = true;
uniform float alb = 1.0;
uniform float sway = 0.05;
uniform float sakura = 0.0;        // 按位置取随机数，这么多比例的绿树换成樱花（城里行道树用）
uniform float fade_at = 0.0;       // > 0：离镜头这么远缩没
uniform float puff = 0.6;
uniform float edge_k = 0.5;
uniform float trans_k = 1.0;
uniform float shade_min = 0.16;
uniform float flow = 0.8;          // 卡片顺着枝梢方向转几成（0 = 只随机转）
uniform float self_gap = 0.7;
#include "res://shaders/haru/zone.gdshaderinc"
varying float spring;
uniform sampler2D street_map : filter_linear, repeat_disable;
#include "res://shaders/city_machi/mc_grove.gdshaderinc"
varying vec3 v_w;
varying vec4 v_c;
varying flat float v_l;
varying float v_tone;
varying float v_s;
void vertex() {
	v_l = UV2.x;
	v_c = COLOR;
	v_s = 0.0;
	vec4 branch_data=hb_branch_data(UV2.y,MODEL_MATRIX[3].xyz,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	vec3 o=branch_data.xyz;
	hb_specimen = fract(dot(floor(o.xz*2.),vec2(.33717,.24973))+.3719);
	vec3 wp = UV2.y< -1024.5?VERTEX+o:(MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	// 叶簇的四角共用静止中心。风吹后的坐标一旦进入随机角哈希，画面和投影就会每帧跳转。
	float ph = VERTEX.x * 1.7 + VERTEX.z * 2.3 + VERTEX.y;
	bool inst = o.z>255.0 && o.z<452.0 && length(VERTEX.xz)<7.0;
	spring = haru_strip(wp.xz);
	if (spring>0.0 && (inst || v_l>200.0)) {
		// 相同坐标取相同树种，近中景使用同一组种子。保留树根、碰撞和通行净高。
		vec2 loc = (inst ? o.xz : wp.xz) - vec2(-32.0,256.0);
		float seed = textureLod(street_map,loc/vec2(128.0,208.0),0.0).b;
		float wind = sin(TIME*0.92 + o.z*0.22 + o.x*0.27 + VERTEX.y*0.4);
		float head = inst ? smoothstep(2.4,6.2,VERTEX.y)*spring : 0.0;
		VERTEX.x += head*(wind*0.083 + (seed-0.5)*0.44);
		VERTEX.y += head*(seed-0.5)*1.12;
		VERTEX.z *= 1.0+head*(0.21-seed*0.33);
		if (inst && v_l < 199.) {
			// 保留低位分叉，让高处枝梢止于叶丛内侧。
			VERTEX.xz *= 1.-.086*head;
			VERTEX.y -= .12*head;
		}
		if (v_l>200.0 && v_c.r>v_c.g*0.97 && seed<0.999) {
			vec3 pear = mix(vec3(0.28,0.54,0.34),vec3(0.72,0.83,0.32),seed*1.65);
			vec3 pink = mix(vec3(1.0,0.79,0.81),vec3(0.98,0.925,0.97),seed);
			float green = 1.0-step(0.41,seed);
			vec3 hue = mix(pink,pear,green);
			v_c.rgb=mix(v_c.rgb,hue*(v_c.r*0.91+0.067)*mix(0.79,1.06,smoothstep(2.7,6.0,VERTEX.y)),spring);
		}
	}
	if (v_l > 199.0) {
		float s = length(MODEL_MATRIX[0].xyz);
		vec2 q = fract(UV * vec2(4.0, 2.0)) - 0.5;
		float size = v_l - 200.0;
		if (inst && UV.y < .5 && size > .02) {
			size *= 1.+spring*(.043+.082*hb_specimen);
		}
		bool fixed_leaf = size < 0.005;
		if (fade_at > 0.0) { size *= clamp((fade_at - distance(o, CAMERA_POSITION_WORLD)) / (fade_at * 0.25), 0.0, 1.0); }
		float a = (fract(sin(ph * 12.9898) * 43758.5453) - 0.5) * (v_c.a > 0.5 ? 1.6 : 0.0);      // 每张卡转个角度，图案不重样（a 通道 < 0.5 = 站直不转，草用）
		vec2 r = vec2(q.x * cos(a) - q.y * sin(a), q.x * sin(a) + q.y * cos(a));
		vec2 wob = vec2(sin(TIME * 1.5 + o.x * 0.11 + ph), cos(TIME * 1.15 + o.z * 0.09 + ph)) * sway * (v_c.a > 0.5 ? 1.0 : max(0.3 - q.y, 0.0));
		vec3 vx = INV_VIEW_MATRIX[0].xyz;
		vec3 vy = v_c.a > 0.5 ? INV_VIEW_MATRIX[1].xyz : vec3(0.0, 1.0, 0.0);
		if (v_c.a > 0.5 && flow > 0.0) {      // 把随机角度当成一小截随机方向，和「朝外」的方向加起来再归一：正对镜头的卡也不会乱跳
			vec3 nw = normalize(mat3(MODEL_MATRIX) * NORMAL);
			vec2 up = vec2(dot(nw, vx), dot(nw, vy)) * flow * 2.2 + vec2(sin(a), cos(a));
			up /= max(length(up), 1e-3);
			r = vec2(q.x * up.y - q.y * up.x, q.x * up.x + q.y * up.y);      // q.y 朝下为正
		}
		vec3 d = vx * (r.x * size + wob.x) - vy * (r.y * size + wob.y * 0.5);
		if (fixed_leaf) {
			float lift = smoothstep(0.02, 0.6, length(VERTEX.xz)) * 0.25;
			d = (vx * wob.x - vec3(0.0, wob.y, 0.0)) * lift;
			r = vec2(0.0);
		}
		v_s = fixed_leaf ? 0.1 : size * s;
		VERTEX += (d * mat3(MODEL_MATRIX)) / (s * s);
		if (IN_SHADOW_PASS) { VERTEX -= (INV_VIEW_MATRIX[2].xyz * mat3(MODEL_MATRIX)) * self_gap / (s * s); }      // 投影时往背光方向退一点：同一团花里不互相切影子，落在地上、别的花团上的影子不变
		NORMAL = normalize(NORMAL + ((vx * r.x - vy * r.y) * 1.1 * puff) * mat3(MODEL_MATRIX) / s);
		if (sakura > 0.0 && fract(sin(dot(floor(o.xz * 2.0), vec2(12.9898, 78.233))) * 43758.5453) < sakura) {
			float k = smoothstep(0.50, 0.84, v_c.g);
			v_c.rgb = mix(vec3(0.90, 0.60, 0.72), vec3(1.0, 0.90, 0.94), k);
			UV.x += UV.x < 0.5 && UV.y < 0.5 ? 0.5 : 0.0;
		}
	}
	if(UV2.y< -1024.5){ VERTEX=(VERTEX+o)*branch_data.w; }
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (see_p.w > 0.0 && !IN_SHADOW_PASS) {
		float see = see_tube(v_w, CAMERA_POSITION_WORLD, see_p);
		if (see > 0.01 && see_cut(FRAGCOORD.xy, VIEWPORT_SIZE.y, see)) { discard; }
	}
	vec3 c = v_c.rgb;
	if (v_l < 199.) { c=hb_trunk(c,v_w,hb_specimen); }
	v_tone = 0.5;
	if (v_l > 199.0) {
		if (!FRONT_FACING) { NORMAL = -NORMAL; }      // 双面渲染会把背面的法线翻过来，叶簇的法线是算好的朝向，翻回去
		if (UV.x > -0.5) {
			vec4 t = hb_spray(UV,false,hb_specimen);
			vec2 ts = vec2(2048.,1024.);      // 网页档没有 textureQueryLod，自己按导数算
			vec2 dx = dFdx(UV) * ts;
			vec2 dy = dFdy(UV) * ts;
			float lod = 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-4));
			if (t.a * (1.0 + max(lod, 0.0) * 0.28) < 0.42) { discard; }
			v_tone = t.r;
			float pk = clamp((max(v_c.r, v_c.b) - v_c.g) * 10.0, 0.0, 1.0);
			c *= mix(mix(vec3(0.78, 0.84, 0.78), vec3(0.82, 0.72, 0.81), pk), mix(vec3(1.10, 1.06, 1.02), vec3(1.10, 1.08, 1.08), pk), t.r);      // SCN-12：暗叶只比亮叶深两成，树冠是干净的亮绿，不掺灰紫
			if (t.g > 0.5) { c = mix(vec3(0.98, 0.76, 0.20), vec3(0.99, 0.97, 0.94), smoothstep(0.4, 0.7, t.r)); }      // 野花：白瓣黄心
			c = mix(c, c * vec3(0.62, 0.70, 0.58), smoothstep(0.4, 0.6, t.b));
			c *= 1.-vec3(.038,.136,.096)*pk*t.g;                                             // 细枝
		}
	}
	if (v_l > 199.0) { LIGHT_VERTEX = VERTEX + normalize(NORMAL) * v_s * (0.40 + (v_tone - 0.5) * 0.45); }      // 收影子的位置按小圆团鼓出来、按花叶明暗错开：影子边界跟着花走，不是卡片和卡片相交的直线
	ALBEDO = (srgb_in ? pow(clamp(c, vec3(0.0), vec3(1.0)), vec3(2.2)) : clamp(c, vec3(0.0), vec3(1.0))) * alb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	HB_CAP
}
void light() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 lc = LIGHT_COLOR / (PI * PI) ;
#else
	vec3 lc = LIGHT_COLOR / PI;
#endif
	if (LIGHT_IS_DIRECTIONAL) {
		bool lf = v_l > 199.0;
		float ndl = dot(NORMAL, LIGHT);
		float cast = mix(lf ? shade_min : 0.0, 1.0, smoothstep(0.3, 0.7, ATTENUATION));
		float a = lf ? smoothstep(-0.12, 0.42, ndl + (v_tone - 0.5) * edge_k) : smoothstep(0.0, 0.2, ndl);
		float pink = clamp((max(v_c.r, v_c.b) - v_c.g) * 10.0, 0.0, 1.0);
		vec3 dark = lf ? mix(vec3(0.05, 0.12, 0.05), vec3(0.21, 0.14, 0.16), pink) : vec3(0.0);
		vec3 tr = mix(vec3(0.50, 0.62, 0.06), vec3(0.62, 0.36, 0.48), pink) * (lf ? trans_k : 0.0) * pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 2.0) * (1.0 - a) * cast;
		float soft = mix(lf?0.13:0.0,1.0,ATTENUATION);
		float wrap = clamp((ndl+0.38)*0.74,0.0,1.0);
		vec3 trans = mix(vec3(0.63,0.71,0.23),vec3(0.89,0.49,0.40),pink);
		vec3 direct = vec3(lf?wrap:clamp(ndl,0.0,1.0))*soft;
		if(lf) direct += trans*(1.0-wrap)*soft*(0.15+0.55*v_tone)*pow(max(0.0,dot(-VIEW,LIGHT)),1.4);
		DIFFUSE_LIGHT += lc * mix(mix(dark,vec3(1.0),a*cast)+tr*0.8,direct,spring);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0) * 0.45;
	}
}

