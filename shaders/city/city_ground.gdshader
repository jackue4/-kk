shader_type spatial;
// 涩谷关卡的地面：按烘好的地面图（city_data.gd 的 gmap）分沥青路 / 人行道砖 / 广场石板 / 草地 / 道砟，
// 路沿石按路面覆盖率（4 倍超采样烘的，线性插值后边缘是平滑的）画，楼脚按离楼距离压暗一圈。
render_mode cull_back;
#include "res://shaders/city/hb_cap.gdshaderinc"
// 12-09 晚起走游戏的两段式三渲二光照（同 city_bldg）：楼的投影是一整块干净的蓝紫，颜色是平涂的，所以细碎的噪声都收小了
#define HB_REACH
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"

uniform sampler2DArray street_data : filter_linear, repeat_disable;
uniform bool fitted = false;
// 非分区地面也用 street_data 的第 0 层，避免 WebGL 给未选中的分支另占采样槽。
// PF-55n：gmap 现在是 RG8（R = 路面覆盖率，G = 离楼距离；原 RGBA8 的 G、B）。--pf55n-baseline 对照时传原 RGBA8，置 true 读 .gb
uniform bool gmap_rgba = false;
uniform sampler2D gcls : filter_nearest, repeat_disable;
uniform float half_n = 1024.0;
uniform float n_px = 2048.0;
uniform bool srgb_in = true;            // 同 city_bldg：手写颜色是 sRGB，Forward+ 转线性
// 12-09 晚循环世界：世界按 period 米首尾相接（0 = 不循环）。邻格的复制体（city_world._build_mirrors）节点在 ±period 外，
// 按节点位置（每块地面一个常数）折回那一格再查地面图 / 算花纹，接缝两边对得上；离镜头多远还是按真实位置 v_wp 算
uniform float period = 0.0;
uniform float pave_dim = 0.0;           // 夜里地面压几成，沥青再多压七成：大广场不再是一整片亮蓝，路面保持深色
uniform float spill = 0.0;              // 夜里店面照到门前地上的暖光（city_mood 按时辰给，12-16）
// PF-52b：路面漆（斑马线 stripes + 车道线 dashes，4.6 万条）从道具实例改成在这里画。数据是 city_bake.py 烘的
// road_paint.bin（矢量贴图，见 write_road_paint）：全城按 paint_cell 米切格，paint_idx 每格一个像素 = 「从第几项起（RGB 24 位）、
// 有几项（A）」，paint_data 每项一个 RGBAH 像素 = 一条漆（中心相对格心的 x / z、长轴单位向量 ×（尺寸类型 + 1））。
// 0.15 米的车道线按光栅贴图存要 8 像素/米、几十 MB，矢量存全城才 2.3 MB，近看边缘也是锐的。
// 由 city_props.gd 在道具阶段绑上（paint_on）；旧包 / 对照开关不绑，照旧建实例，这里整段跳过。
uniform bool paint_on = false;
uniform sampler2D paint_idx : filter_nearest, repeat_disable;
uniform sampler2D paint_data : filter_nearest, repeat_disable;
uniform float paint_cell = 4.0;
uniform float paint_span = 960.0;       // 漆的坐标范围 [-span, span)，循环世界 = period / 2
uniform int paint_grid = 480;
uniform int paint_w = 1024;
uniform vec4 paint_sz0;                 // 尺寸类型 (半长, 半宽)：sz0 = 类型 0、1，sz1 = 2、3 ……
uniform vec4 paint_sz1;
uniform vec4 paint_sz2;
uniform vec4 paint_sz3;
uniform float paint_far = 600.0;        // 原 Markings 的可见距离（手机 ×0.7），最后 10% 淡出
// SCN-01：街区局部距离场，详见 _tasks/city_walk/bake.gd。
uniform float hb_rain = 0.;
uniform sampler2D walk_lane : filter_linear, repeat_disable;
uniform float walk_lane_on = 0.0;
#include "res://shaders/city/hb_center.gdshaderinc"
#include "res://shaders/city/hb_projection.gdshaderinc"
#include "res://shaders/city/hb_tar.gdshaderinc"
uniform float hb_grain_on = 0.0;
uniform vec4 walk_rect = vec4(86.0, 6.0, 28.0, 56.0);

uniform float hb_lod = 0.0;
varying vec3 v_wp;
varying vec2 v_off;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_off = vec2(0.0);
	if (hb_lod > 0.0) {
		// 近格无 UV，独立远格记 1，过渡区远格存原格中心。移到同一点以剔除整个三角形。
		bool fine = UV.x < 0.5;
		vec3 center = fine ? MODEL_MATRIX[3].xyz : vec3(UV.x-2048.0,0.,UV.y);
		if ((fine || UV.x > 1024.0) && (fine != (distance(center,CAMERA_POSITION_WORLD) < hb_lod))) {
			VERTEX = vec3(0.0);
		}
	}
	if (period > 0.0) {
		vec2 np = MODEL_MATRIX[3].xz;
		v_off = (mod(np + period * 0.5, period) - period * 0.5) - np;
	}
}

// Use an integer lattice. Fractional sine arguments rounded differently on
// neighbouring cells can turn smooth, distant grass or asphalt into squares.
float h21(vec2 p) {
	highp uvec2 corner=uvec2(ivec2(floor(p)));
	highp uint seed=corner.x*1664525u + corner.y*1013904223u + 31337u;
	seed=2246822519u*(seed^(seed>>15u));
	seed=(seed^(seed>>13u))*3266489917u;
	return float(seed>>8u)*(1./16777216.);
}
// PF-184 电脑原生端（scripts/pc/pc_ground.gd）：GND_PC 只多两层「用不上就不算」的判断，画面不变；GND_NO_* 是这块地上没有的段落，
// 整段不编进去。GND_GRID：格点上的随机数存成一张 2048² 的图，和下面现算的同一套数，一次取回四个角，顶四次整数散列。
#ifdef GND_GRID
uniform sampler2D noise_grid : filter_nearest, repeat_enable;
float vnoise(vec2 p) {
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	// 不用显卡自带的线性插值：那个只有 1/256 格的精度，草色的边会跳
	vec4 c = textureGather(noise_grid, (floor(p) + 1.0) * (1.0 / 2048.0) + 0.5);
	return mix(mix(c.w, c.z, f.x), mix(c.x, c.y, f.x), f.y);
}
#else
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
#endif
float fbm(vec2 p) {
	return vnoise(p) * 0.5 + vnoise(p * 2.07 + 3.1) * 0.3 + vnoise(p * 4.3 + 7.7) * 0.2;
}

// 留出实测内环、步行区与专门绘制的街区。
bool boulevard_cell(vec2 cell) {
	vec2 grid=abs(cell);
	return dot(cell,cell)>=10. && max(grid.x,grid.y)<=7. && !(grid.x<.5 && cell.y==3.) &&
		!(cell.x==-6. && cell.y==-6.) && !(cell.x==6. && cell.y==-5.) && !(cell.x==-6. && cell.y==5.) &&
		!(cell.x==6. && cell.y==2.) && !(cell.x==-2. && cell.y==6.) && !(cell.x==2. && cell.y==-6.);
}

vec2 street_widths(vec2 cell) {
	return vec2(13.)-5.*mod(abs(cell),vec2(2.));
}

// 一维盒式过滤：像素足迹 f 宽的窗口里，[-h, h] 占多少
float paint_box(float x, float h, float f) {
	return clamp((min(x + f * 0.5, h) - max(x - f * 0.5, -h)) / f, 0.0, 1.0);
}
// 本格几条漆的覆盖率取最大；dpx / dpy 是 p 的屏幕导数（在 fragment 开头算，循环里不能求导）
float road_paint(vec2 p, vec2 dpx, vec2 dpy, bool at_curb) {
	vec2 q = p + paint_span;
	if (period > 0.0) {
		q = mod(q, period);
	}
	ivec2 cell = clamp(ivec2(floor(q / paint_cell)), ivec2(0), ivec2(paint_grid - 1));
	ivec4 head = ivec4(round(texelFetch(paint_idx, cell, 0) * 255.0));
	int cnt = head.a;
	if (cnt == 0) {
		return 0.0;
	}
	int start = head.r + head.g * 256 + head.b * 65536;
	vec2 rel = q - (vec2(cell) + 0.5) * paint_cell;
	// 旧的细虚线一直贯穿路口，外城每组斑马线的外边是半幅路宽加 7 米。
	// SCN-12：离路沿一米内的细线也不要，那条路边线和 kerb_paint 的白线只隔十来厘米，会成双线
	bool break_lane=at_curb;
	if(!at_curb && fitted && dot(p,p)>78000.) {
		vec2 grid=floor(p/120.+.5);
		vec2 curb=abs(p-grid*120.)-street_widths(grid);
		break_lane=max(curb.x,curb.y)<8.31 && boulevard_cell(grid);
	}
	float cov = 0.0;
	for (int k = 0; k < cnt; k++) {
		int e = start + k;
		vec4 m = texelFetch(paint_data, ivec2(e % paint_w, e / paint_w), 0);
		float mlen = length(m.zw);
		int t = int(mlen + 0.5) - 1;
		vec2 u = m.zw / mlen;
		vec2 v = vec2(-u.y, u.x);
		vec4 pair = t < 2 ? paint_sz0 : (t < 4 ? paint_sz1 : (t < 6 ? paint_sz2 : paint_sz3));
		vec2 hs = (t % 2 == 0) ? pair.xy : pair.zw;
		if(break_lane && min(hs.x,hs.y)<.1) {continue;}
		vec2 d = rel - m.xy;
		// 足迹按漆的两条轴分别投影（斜看时沿视线方向更宽），封顶 1 米 = 烘焙时格外多收的 0.5 米 × 2
		float fu = clamp(abs(dot(dpx, u)) + abs(dot(dpy, u)), 0.002, 1.0);
		float fv = clamp(abs(dot(dpx, v)) + abs(dot(dpy, v)), 0.002, 1.0);
		cov = max(cov, paint_box(dot(d, u), hs.x, fu) * paint_box(dot(d, v), hs.y, fv));
		if (cov >= 1.0) {
			break;
		}
	}
	return cov;
}

// 外城路网由 _tasks/city_life/roads.py 的 120 m 网格生成，半幅宽 13 或 8 m。
// 只在规则街段标线，内环实测路、樱丘和专用街区各自保留原标记。
// foot = 一个像素在世界 x / z 方向各盖多宽：顺着路看，横向仍然是锐的
vec3 boulevard_paint(vec3 base,vec3 asphalt,vec2 p,vec2 foot,float px,float dist) {
	vec2 cell=floor(p/120.+.5);
	vec2 center=cell*120.;
	vec2 local=p-center;
	vec2 grid=abs(cell);
	if(!boulevard_cell(cell)) {return base;}
	vec2 half_w=street_widths(cell);
	float fw=clamp(px,.009,.192);
	float amount=1.-smoothstep(90.,192.,dist);
	// Yellow keep-clear hatching. Avoid the existing zebra crossings and diagonal scramble.
	vec2 extent=half_w-vec2(2.72);
	vec2 delta=extent-abs(local);
	float amber=0.;
	float white=0.;
	float inset=min(delta.x,delta.y);
	if (inset>-.21 && max(half_w.x,half_w.y)>12. && mod(grid.x+grid.y*2.,3.)>.5) {
		vec2 diag=vec2(local.x+local.y,local.x-local.y);
		vec2 lines=abs(fract(diag/3.62+.5)-.5)*2.56;
		float hatch=min(lines.x,lines.y);
		float boundary=abs(inset);
		amber=(1.-smoothstep(.073-fw,.073+fw,min(boundary,hatch)))*smoothstep(-.065-fw,-.065+fw,inset)*min(1.,.11/fw);
	}
	bool ns=abs(local.x)<abs(local.y);
	vec2 q=ns ? local : vec2(-local.y,local.x);
	float side=ns ? half_w.x : half_w.y;
	float other=ns ? half_w.y : half_w.x;
	vec2 wide=ns ? foot : foot.yx;
	float s=abs(q.y)-other;
	float along=abs(q.x);
	if (s>7.5 && along<side) {
		float inside=smoothstep(7.5,7.68,s);
		float gutter=side-along;
		if (q.x*q.y<0. && along>.61 && gutter>.97) {
			white=paint_box(s-8.21,.173,wide.y);
			// Direction arrows are centred on the incoming lane in left-hand traffic.
			bool outer=side>12. && along>5.;
			float offset=along-(outer ? 6.8 : 3.2);
			float x=abs(offset);
			float tip=s-12.91;
			float stem=max(x-.132,abs(tip-2.58)-1.73);
			float head=max(x-.524*tip,max(-tip,tip-1.57));
			float arrow=min(stem,head);
			if(side>12.) {
				float lateral=offset*(outer?1.:-1.);
				float bent=tip-2.71+.76*min(.52,lateral);
				float arm=max(abs(bent)-.149,abs(lateral-.61)-.61);
				float turn=max(abs(bent)-.623*(1.64-lateral),max(.811-lateral,lateral-1.64));
				arrow=min(arrow,min(arm,turn));
			}
			white=max(white,1.-smoothstep(-fw,fw,arrow));
			float diamond=abs(x*.99+abs(s-30.)*.43-.76);
			white=max(white,(1.-smoothstep(.069-fw,.069+fw,diamond))*min(1.,.1/fw));
		}
		if (side>12.) {
			// Remove the former white centre dash under both halves of the new double line.
			base=mix(base,asphalt,inside*(1.-smoothstep(.22,.39,along))*(1.-smoothstep(126.,192.,dist)));
			amber=max(amber,paint_box(along-.21,.071,wide.x));
		}
		white*=inside;
		amber*=inside;
	}
	base=mix(base,vec3(.885,.89,.885),amount*white);
	return mix(base,vec3(.93,.745,.27),amount*amber);
}

// The first 16 rows map the existing 120 m city cells to 126 m distance fields.
// The atlas follows terrain coordinates, including under the elevated roads.
uniform sampler2D hb_bloom : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float hb_bloom_on=0.;
uniform sampler2D hb_gardens : filter_linear, repeat_disable;
uniform float hb_gardens_on=0.0;

// SCN-12：全城草地同一对深浅
const vec3 LAWN_LO=vec3(.45,.635,.33);
const vec3 LAWN_HI=vec3(.555,.722,.385);

float garden_edge(float d,float radius,float aa) {
	return (1.-smoothstep(radius-aa,radius+aa,abs(d)))*min(1.,1.2*radius/aa);      // 线比像素细时按宽度淡掉
}

// Station bank, from the last 126 rows of the shared garden lookup.
// The lane, walk and planting beds use separate signed distances. Their
// markings stay anchored to the same slope when the view LOD changes.
vec3 ridge_floor(vec3 base,vec2 p,vec2 deriv_x,vec2 deriv_y) {
	float t=-p.y;
	float row=min(p.x-48.,38.)*2.35+max(p.x-86.,0.)*.79;
	vec2 addr=vec2(t*4.,898.+row);
	vec4 site=textureLod(hb_gardens,addr/1024.,0.);
	vec3 shade=vec3(1.)-vec3(.11,.09,.05)*site.b;
	if(site.a<.001){return base*shade;}
	float big=fbm(p*.045);
	float aa=clamp(.48*(length(deriv_x)+length(deriv_y)),.006,.59);
	float close=1.-smoothstep(.076,.32,aa);
	float lane=(site.r-.5)*12.;
	float path=(site.g-.5)*7.;
	// Lime grass, clover and summer heads of flowers across the bank.
	vec3 leaf=mix(LAWN_LO,LAWN_HI,smoothstep(.267,.723,big*.67+vnoise(p*.27)*.33));
	if(path>-.8 && aa<.4 && hb_bloom_on>.5) {
		vec4 turf=textureGrad(hb_bloom,(fract(p*.359)*251.+2.5)/vec2(1024.,512.),
				deriv_x*vec2(.088,.176),deriv_y*vec2(.088,.176));
		leaf*=.97+.05*turf.a+.04*turf.r;
		float bloom=turf.g*close*smoothstep(.42,.70,big);
		leaf=mix(leaf,mix(vec3(.999,.946,.775),vec3(.954,.661,.441),turf.b),bloom*.74);
	}
	// Machine-cut ashlar, staggered granite border and inset brass strip.
	vec2 bed=p*vec2(1.023,2.045);
	bed.x+=.5*mod(floor(bed.y),2.);
	vec2 grid=fract(bed);
	float joint=min(min(grid.x,1.-grid.x),min(grid.y,1.-grid.y)*.488);
	vec3 basalt=mix(vec3(.745,.73,.70),vec3(.775,.765,.74),vnoise(floor(bed)*1.73));
	basalt*=1.-.18*garden_edge(joint,.009,aa);
	if(t<24.){basalt=mix(basalt,base,.32);}
	basalt=mix(basalt,vec3(.46,.54,.56),garden_edge(path,.181,aa));
	basalt=mix(basalt,vec3(.90,.78,.50),garden_edge(path+.078,.032,aa));
	vec3 result=mix(basalt,leaf,smoothstep(.17-aa,.19+aa,path));
	// Two directions of an ochre jogging path. The dashed lines end at the
	// station apron. At the side exit the stone branch keeps going uphill.
	float track=abs(lane);
	if(track<2.53) {
		vec3 red=mix(vec3(.76,.42,.34),vec3(.84,.51,.41),smoothstep(-.13,.12,lane));
		float start=smoothstep(17.44,18.21,t)*(1.-smoothstep(215.33,217.44,t));
		float stripe=garden_edge(track-1.437,.054,aa);
		float dash=garden_edge(lane,.043,aa)*garden_edge((fract(t*.36)-.5)/.36,.73,aa);
		float check=garden_edge(abs(t-23.19)-.324,.193,aa)*step(.5,fract(lane*1.36+step(23.19,t)*.5));
		float mark=max(max(dash,stripe),check);
		float direction=abs(fract(t*.076)*13.1579-6.58+abs(track-.729)*sign(lane));
		mark=max(mark,garden_edge(direction,.079,aa)*garden_edge(track-.729,.364,aa));
		red=mix(red,vec3(.925,.92,.88),mark);
		result=mix(result,red,start*garden_edge(track,1.588,aa));
	}
	if(t>68. && p.x>65.) {
		// The original railway's thin rails disappear inside the 8 m ground
		// patches. Keep a bed and ties attached to the sampled train curve.
		float rail=abs(p.x-67.-7.*textureLod(hb_gardens,vec2(addr.x,898.5)/1024.,0.).r);
		if(rail<2.59){
			float gauge=garden_edge(rail-.72,.076,aa);
			vec3 gravel=vec3(.50,.51,.525);
			float tie=garden_edge((fract((t-.24)*1.613)-.5)*.62,.118,aa);
			gravel=mix(gravel,vec3(.57,.50,.44),tie*garden_edge(rail,1.16,aa));
			gravel=mix(gravel,vec3(.38,.41,.43),garden_edge(rail-.72,.143,aa));
			gravel=mix(gravel,vec3(.784,.833,.858),gauge);
			result=mix(result,gravel,garden_edge(rail,1.537,aa+.073)*smoothstep(68.,73.,t));
		}
	}
	return mix(base,result,site.a)*shade;
}

vec3 garden_floor(vec3 base,vec2 p,vec2 deriv_x,vec2 deriv_y,bool grass) {
	ivec2 sector=ivec2(floor(p/120.))+ivec2(8);
	if(any(lessThan(sector,ivec2(0)))||any(greaterThanEqual(sector,ivec2(16)))){return base;}
	vec4 desc=floor(texelFetch(hb_gardens,sector,0)*255.+.5);
	if (desc.x<.5) {return base;}
	vec2 local=p-(vec2(sector)-7.5)*120.;
	vec2 rel=local-(desc.zw-128.)*.5;
	vec2 spec=texelFetch(hb_gardens,sector+ivec2(16,0),0).rg*255.;
	float extent=floor(spec.r+.5)*.5;
	if(max(abs(rel.x),abs(rel.y))>extent+.1){return base;}
	float index=desc.x-1.;
	float theme=desc.y;
	vec2 cell=vec2(mod(index,8.),floor(index*.125));
	vec2 read_uv=(cell*126.+vec2(63.,79.)+local)/1024.;
	vec4 tex=textureLod(hb_gardens,read_uv,0.);
	float lane=(tex.r-.5)*12.5;
	float circle=(tex.a-.5)*12.5;
	float aa=clamp(.51*(length(deriv_x)+length(deriv_y)),.009,.89);
	float detail=1.-smoothstep(.05,.20,aa);
	float big=fbm(p*.045);
	// Filtered cut flowers in the same palette up close.
	vec2 botany = fract(p*.38);
	vec4 meadow=vec4(.42,.22,.05,.44);
	if(aa<.44 && hb_bloom_on>.5) {
		meadow=textureGrad(hb_bloom,(botany*251.+2.5)/vec2(1024.,512.),
						deriv_x*vec2(.0932,.1864),deriv_y*vec2(.0932,.1864));
	}
	float meadow_tone=big*.79+vnoise(p*.213+12.)*.21;
	vec3 root=mix(LAWN_LO,LAWN_HI,smoothstep(.255,.745,meadow_tone));
	// Old cross paving and grass used different source colours. Share the same undergrowth.
	root*=.975+.06*meadow.a;
	if(grass){root=mix(root,base,.68);}
	float petals=tex.g;
	if(petals>.05) {
		vec3 bud=theme<.5?vec3(.99,.64,.23):(theme<2.5?vec3(1.,.845,.484):(theme<3.5?vec3(.99,.54,.64):vec3(.76,.65,.94)));
		vec3 bed=mix(vec3(.34,.52,.28),vec3(.60,.74,.36),meadow.r);
		bud=mix(bud,vec3(.988,.94,.87),smoothstep(.43,.65,big));
		bud=mix(bud,vec3(.967,.578,.129),meadow.b);
		root=mix(root,mix(bed,bud,meadow.g),smoothstep(.05,.75,petals)*.97);
	}
	float near_lane=min(abs(rel.x),abs(rel.y));
	float crossbar=(extent>37.?near_lane-1.92:10.);
	if(abs(theme-1.)<.45) {
		// Three lanes either side of the reference line. A timed start gantry spans the outside straight.
		float width=3.18;
		float line=abs(fract(lane/1.06+.5)-.5)*1.06;
		float paint=max(garden_edge(line,.046,aa),garden_edge(abs(lane)-width,.102,aa));
		float field=smoothstep(-.14,.14,sin(rel.x*.748));
		if(lane<0.) {root=mix(root,mix(vec3(.46,.68,.34),vec3(.52,.74,.38),field),.59);}
		float last=garden_edge(circle,.459,aa);
		float squares=mod(floor(lane*3.2)+floor(circle*3.2),2.);
		paint=max(paint,last*mix(.52,squares,detail));
		vec3 track=mix(vec3(.78,.43,.35),vec3(.83,.49,.39),smoothstep(-3.2,3.2,lane));
		track=mix(track,vec3(.925,.92,.88),paint);
		root=mix(root,track,garden_edge(lane,width+.16,aa));
		if(lane<-4.) {
			float finish=min(abs(near_lane-.14),abs(length(rel)-8.0));
			float chalk=garden_edge(finish,.064,aa);
			root=mix(root,vec3(.899,.902,.756),chalk*.67);
		}
	} else {
		// Pavers line the existing accessible cross, the loop and each entry plaza.
		float curb=min(min(lane,crossbar),circle);
		curb=max(curb,(tex.b-.94)*12.);
		float cover=1.-smoothstep(.03-aa,.03+aa,curb);
		float accent=garden_edge(curb+.24,.097,aa);
		float seam=garden_edge(curb+.49,.027,aa);
		vec2 brick=p*vec2(.97,1.89);
		brick.x+=mod(floor(brick.y),2.)*.5;
		vec2 gap=abs(fract(brick)-.5);
		float joint=garden_edge(.5-max(gap.x,gap.y),.018,aa*1.36);
		float tone=mix(.5,h21(floor(brick)),detail);
		vec3 stonework=mix(vec3(.745,.73,.70),vec3(.78,.765,.73),tone);
		vec3 trim=vec3(.44,.35,.281);
		if(theme<.5){
			stonework*=vec3(1.04,.97,.88);
			trim=vec3(.641,.323,.215);
		} else if(abs(theme-2.)<.5){
			stonework*=vec3(.88,.96,.99);
			trim=vec3(.985,.751,.372);
			float compass=garden_edge(length(rel)-12.2,.177,aa);
			accent=max(accent,compass);
		} else if(abs(theme-3.)<.5) {
			stonework*=vec3(.96,.99,1.02);
			trim=vec3(.11,.522,.545);
		} else if(theme<4.5) {
			trim=vec3(.43,.364,.461);
		}
		stonework=mix(stonework,trim,accent);
		stonework*=1.-.12*seam-.11*joint*detail;
		root=mix(root,stonework,cover);
		if(grass){root*=1.-.13*garden_edge(curb-.18,.19,aa);}
	}
	// SCN-12：树冠压暗只留一点，树自己有太阳影子，再压就成一团假圆影
	return root*(1.-vec3(.11,.09,.05)*tex.b);
}

// SCN-12：路沿只留浅石面、排水沟、一道接缝、路边白线，人行道上一条盲道。
// dist = 离路沿的米数（正 = 路面），foot = 一个像素在这个方向上盖多宽；线都按盖住的比例上色，远了自己淡掉，不断成虚线
const float KERB_GUIDE=3.60;      // 盲道中线、砖带外沿离路沿多远。城区距离场（hb_kerb.bin）按这两个数避让道具
const float KERB_BRICK=4.12;
vec3 kerb_paint(vec3 base,vec2 p,float dist,vec2 normal2,float foot,float px,bool walk) {
	float along=abs(normal2.x)>abs(normal2.y)?p.y:p.x;
	if(abs(dist-.205)<.405+foot) {
		vec4 half_w=vec4(.10,.15,.018,.06);
		vec4 line=clamp(min((half_w-abs(dist-vec4(-.10,.15,0.,.55)))/foot+.5,2.*half_w/foot),0.,1.);
		base=mix(base,vec3(.835,.83,.81),line.x);
		base=mix(base,vec3(.66,.665,.675),line.y);
		// 两米一条接缝，只在近处看得见
		float joint=paint_box((fract(along*.5)-.5)*2.,.009,px)*(1.-smoothstep(.02,.06,px));
		base*=1.-.24*joint*min(1.,line.x+line.y);
		base*=1.-.30*line.z;
		base=mix(base,vec3(.885,.89,.885),line.w);
	}
	if(!walk) {return base;}
	float guide=dist+(fitted?KERB_GUIDE:.445);
	float cover=paint_box(guide,fitted?.167:.125,foot);
	if(cover>.001) {
		float k=1.;
		float close=1.-smoothstep(.011,.034,px);
		if(close>0.) {
			vec2 bump=fract(vec2(along,guide)/.0685+.5)-.5;
			float bars=smoothstep(.23,.36,abs(fract(along/5.46)-.5));
			float top=mix(length(bump),abs(bump.y),bars);
			float crown=(1.-smoothstep(.145,.298,top))*(.05+.36*dot(bump,vec2(-.91,-.55)));
			k+=close*(crown-.10*paint_box((fract(along/.342)-.5)*.342,.009,px));
		}
		base=mix(base,vec3(.93,.745,.27)*k,cover);
	}
	return fitted ? mix(base,vec3(.84,.835,.82),paint_box(dist+KERB_BRICK,.103,foot)) : base;
}

void fragment() {
	vec2 uv = (v_wp.xz + v_off + half_n) / n_px;
	vec2 g;
	if(fitted) {
		vec2 coord=clamp(v_wp.xz+v_off+960.,vec2(.0),vec2(1920.));
		vec2 halfmap=step(vec2(960.),coord);
		g=texture(street_data,vec3((coord-halfmap*960.+2.)/964.,halfmap.x+2.*halfmap.y)).rg;
	} else {
		vec4 g4=texture(street_data,vec3(uv,0.0));
		g=gmap_rgba?g4.gb:g4.rg;
	}
	int cls = int(texture(gcls, uv).r * 255.0 + 0.5);
	vec2 p = v_wp.xz + v_off;
	// 路面漆的盒式过滤要用 p 的导数；放在所有分支之前求，保证在一致控制流里
	vec2 p_dx = dFdx(p);
	vec2 p_dy = dFdy(p);
	// 没有街道分区的图只有覆盖率，换算成米只用来画路缘（和精简版同一条）
	float curb_m=fitted?(g.x*255.-128.)*.04:(g.x-.5)*2.;
	float curb_x=dFdx(curb_m);
	float curb_y=dFdy(curb_m);
	vec2 normal2=vec2(curb_x*p_dy.y-curb_y*p_dx.y,curb_y*p_dx.x-curb_x*p_dy.x);
	float foot=max(abs(curb_x)+abs(curb_y),.002);
	float road=clamp(curb_m/foot+.5,0.,1.);
	// 平地只留二十米级的一层深浅，上下三个百分点
	float wash=.97+.06*vnoise(p*.045);
	vec2 market_uv = (vec2(p.x, -p.y) - walk_rect.xy) / walk_rect.zw;
#ifdef GND_NO_STREET
	const bool in_street = false;
#else
	bool in_street = walk_lane_on > 0.5 && all(greaterThan(market_uv, vec2(0.0))) && all(lessThan(market_uv, vec2(1.0)));
#endif
	vec3 zone = in_street ? textureLod(walk_lane, market_uv, 0.0).rgb : vec3(0.0);
	float edge = (zone.r - 0.5) / 0.32;
	float px = clamp(0.55 * (length(p_dx) + length(p_dy)), 0.003, 0.21);
	float lane = smoothstep(-px, px, edge);
	if(fitted) {
		if(cls==2 || cls==1 || cls==0 || cls==6 || (cls==3 && dot(p,p)<13600.)) {
			cls=curb_m> -KERB_BRICK ? 2 : 0;
		}
	}
	road = max(road, lane);
	vec3 col;
	HbFace finish=hb_face(vec3(p.x,v_wp.y,p.y),NORMAL,mat3(INV_VIEW_MATRIX),length(VERTEX));
#ifdef GND_PC
	col = vec3(0.0);
	if (road < 1.0) {
#endif
	if (cls == 5) {
		col = vec3(0.25, 0.35, 0.42);
	} else {
		// 分片设定不同的铺装。路口不在每个小格任意换一张贴图。
		float ward=h21(floor((p+vec2(81.,66.))/164.));
		int layer=ward<.32?16:(ward<.60?19:(ward<.84?20:18));
		if(cls==2){layer=ward<.65?17:58;}
		if(cls==3){layer=ward<.77?24:55;}
		if(cls==4){layer=3;}
		if(in_street && cls!=3) {layer=19;}
		float pitch_m=cls==3?3.6:(layer==16||layer==17?3.1:3.45);
		// SCN-12：颜色都画在贴图里，一处地面只取一次，不再叠染色、碎砖和颗粒
		col=hb_stock?hb_swatch(finish,layer,pitch_m).rgb:(cls==3?vec3(.54,.70,.345):(cls==2?vec3(.796,.62,.541):vec3(.761,.749,.725)));
		col*=cls==3?mix(vec3(.95,.97,.96),vec3(1.04,1.02,.98),smoothstep(.34,.66,fbm(p*.045))):vec3(wash);
	}
	if (in_street && p.y > -13.0 && (cls == 0 || cls == 2)) {
		// 商店街前沿横向导向砖，门楼中线提示砖用圆点替代凸条。
		float band = max(abs(p.y + 10.54) - 0.219, abs(p.x - 96.4) - 4.88);
		float rail = smoothstep(0.26, 0.38, abs(fract(p.y / 0.108) - 0.5));
		float dots = smoothstep(0.24, 0.36, length(fract(p / 0.075) - 0.5));
		float rib = mix(rail, dots, 1.0 - step(0.66, abs(p.x - 96.4)));
		float seam = 1.0 - 0.10 * smoothstep(0.445, 0.5, abs(fract((p.x - 96.4) / 0.44) - 0.5));
		float raised = mix(seam * (0.94 + 0.08 * rib), 1.0, smoothstep(0.011, 0.034, px));
		col = mix(col, vec3(.93, .745, .27) * raised, 1.0 - smoothstep(-px, px, band));
	}
#ifdef GND_PC
	}
#endif
	// 沥青：一张干净的贴图，不补丁、不油渍、不裂缝
	vec3 asph = vec3(0.0);
#ifdef GND_PC
	if (road > 0.0) {
#endif
	asph = (hb_stock ? hb_asphalt(finish) : vec3(.459, .467, .49)) * wash;
#ifdef GND_PC
	}
#endif
#ifndef GND_NO_GARDEN
	if (hb_gardens_on>.5 && (cls==3 || cls==0) && road<.98) {
		col=garden_floor(col,p,p_dx,p_dy,cls==3);
	}
#endif
#ifndef GND_NO_RIDGE
	if(hb_gardens_on>.5 && road<.98 && p.x>50. && p.x<131. && p.y< -6. && p.y> -244.){
		col=ridge_floor(col,p,p_dx,p_dy);
	}
#endif
	col = mix(col, asph, road);
	if(!(fitted && in_street)) {
		col=kerb_paint(col,p,curb_m,normal2,foot,px,fitted?cls!=3:(cls==0||cls==2));
	}
	if (in_street && edge > -0.47) {
		// 商店街自己的路沿：石面、排水沟、一道缝、白线，和车行道同一套颜色
		float side = smoothstep(17.54,18.03,-p.y)*smoothstep(-59.83,-59.42,p.y);
		float guide = max(.24,side);
		col = mix(col, vec3(.885,.89,.885), garden_edge(edge - .33, .062, px) * side);
		col = mix(col, vec3(.66, .665, .675), garden_edge(edge - .09, .113, px) * guide);
		col = mix(col, vec3(.835, .83, .81), garden_edge(edge + .115, .10, px) * guide);
		col *= 1.0 - 0.30 * guide * garden_edge(edge, .03, px);
		if (lane > 0.99 && px < 0.12) {
			vec2 a = p - vec2(95.15, -26.8);
			vec2 b = p - vec2(100.45, -44.13);
			vec2 cap = dot(a, a) < dot(b, b) ? a : b;
			float r = length(cap);
			float rim = 1.0 - smoothstep(0.011, 0.023 + px, abs(r - 0.347));
			float hatch = step(0.35, abs(fract((cap.x + cap.y) * 25.0) - 0.5)) * (1.0 - smoothstep(0.01, 0.03, px));
			vec3 iron = vec3(0.40, 0.41, 0.43) * (1.0 - 0.12 * hatch - 0.25 * rim);
			col = mix(col, iron, (1.0 - smoothstep(0.372 - px, 0.372 + px, r)) * (1.0 - smoothstep(0.058, 0.12, px)));
		}
	}
	if (in_street && p.y > -18.45 && p.y < -12.52) {
		// 商店街入口嵌黄铜与青绿马赛克。两侧各留约两米宽的连续石面。
		vec2 q = p-vec2(96.45,-14.58);
		float r = length(q);
		float active_k = 1.-smoothstep(1.743-px,1.743+px,r);
		float ring = garden_edge(r-1.596,.031,px)+garden_edge(r-1.29,.027,px);
		float turn = atan(q.y,q.x+.00001);
		float sector = mod((turn+.785398)*1.27323954,1.)-.5;
		float tip = (.415+.766*pow(1.-2.*abs(sector),1.9))*(.931+.12*cos(4.*turn));
		float star = 1.-smoothstep(tip-px,tip+px,r);
		ring += garden_edge(r-.177,.051,px)+garden_edge(r-tip,.032,px);
		float stud = 1.-smoothstep(.054-px,.054+px,length(vec2(r-1.444,sector*1.12)));
		float cuts = mix(.96,1.,h21(floor(q*9.)));
		vec3 base = mix(vec3(.284,.389,.461),vec3(.953,.758,.539),star);
		base = mix(base,vec3(.904,.843,.749),min(1.,ring+stud));
		col = mix(col,base*cuts,.9*active_k);
	}
	// 楼脚只留这一圈软影（离楼 0 ~ 1.1 米）
	float dbl = g.y * 8.0;
	col *= mix(vec3(.80, .84, .91), vec3(1.0), smoothstep(0.0, 1.1, dbl));
	vec3 before_paint=col;
	// 路面漆：原来是贴地的独立面片，不吃楼脚压暗，所以放在压暗之后
	if (paint_on) {
		float pdist = length(CAMERA_POSITION_WORLD - v_wp);
		if (pdist < paint_far) {
			float pc = road_paint(p, p_dx, p_dy, curb_m < .99) * (1.0 - smoothstep(paint_far * 0.9, paint_far, pdist));
			col = mix(col, vec3(.885,.89,.885), pc);
		}
	}

#ifndef GND_NO_BLVD
	if (hb_grain_on>.5 && road>.97 && dot(p,p)>78000.) {
		float street_d=length(CAMERA_POSITION_WORLD-v_wp);
		if (street_d<192.) { col=boulevard_paint(col,before_paint,p,abs(p_dx)+abs(p_dy),px,street_d); }
	}
#endif
	col *= 1.0 - pave_dim * (1.0 + 0.7 * road);      // SCN-12：沥青白天提亮了，夜里多压一档
	hb_solar_cut=hb_street_beam(p,v_wp.y,-VERTEX.z);
	vec3 hb_spill=vec3(0.);
	if(hb_center_on > .5) {
		vec4 street=hb_at(p);
		col*=1.-vec3(.15,.12,.07)*street.g;
		hb_spill=(vec3(1.,.553,.245)*street.b+vec3(.434,.73,1.)*street.a)*(.012+spill*.41);
	}
	float wet=hb_rain*mix(.44,1.,road)*(cls==3?.15:1.);
	col*=1.-wet*.05;
	ALBEDO = srgb_in ? pow(max(col, vec3(0.0)), vec3(2.2)) : col;
	vec3 bounced = vec3(0.0);
	if (spill > 0.001) {
		// 离楼越近越亮，七米外没有；一段亮一段暗（不是家家都开着门）
		float near_b = clamp(1.0 - dbl / 7.0, 0.0, 1.0);
		float open_k = smoothstep(0.30, 0.62, vnoise(p * 0.11 + 5.0));
		bounced = ALBEDO * vec3(1.0, 0.66, 0.35) * near_b * near_b * open_k * spill;
	}
	// 只加漫反射染色，地面无镜面项。
	vec3 shop_light = zone.g * vec3(1.0, 0.42, 0.14) + zone.b * vec3(0.06, 0.75, 1.0);
	if (in_street && spill > 0.01) {
		vec2 entrance = (p - vec2(96.4, -15.55)) * vec2(0.15, 0.21);
		float pool = max(0.0, 1.0 - dot(entrance, entrance));
		bounced += ALBEDO * vec3(0.76, 0.44, 0.29) * spill * pool * pool;
	}
	// 地面调亮以后灯光照地的份额压回来（屏幕色 0.52 倍），夜里不比原来亮
	EMISSION = (bounced + ALBEDO * hb_spill + ALBEDO * shop_light * (0.20 + 0.89 * spill)) * (srgb_in ? .26 : .52);
	// SCN-13：下雨的地面只压暗、不反光（负责人不要地面反射），也就不再取倒影贴图、不进屏幕空间反射
	ROUGHNESS = .92;
	SPECULAR = .046;
	HB_CAP
}
