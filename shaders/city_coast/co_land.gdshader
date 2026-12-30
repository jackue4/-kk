// 涩谷海岸（CO-01）的地表：沙滩 / 草坡 / 岩壁 / 铺装，分区图 co_land（R 沙 G 岩 B 铺装 A 大块深浅）。平涂色块 + 两档草色，不要脏噪声。
shader_type spatial;
#include "res://shaders/city/hb_cap.gdshaderinc"
#ifdef HB_LITE
// 手机：下面几段各只管海岸上一小块地，由 city_area.gd 按地块开。一起带着，不经过它们的地面也要多花十几毫秒
#define HB_FLOW
#else
#define CO_HAMA
#define CO_MEADOW
#define CO_PATH
#define CO_QUAY
#endif
#define CEL_CUT 0.24
#define HB_REACH
#include "res://shaders/city/hb_sun.gdshaderinc"
#include "res://shaders/city/hb_page.gdshaderinc"
#ifdef CO_HAMA
#include "res://shaders/city_coast/hama_lane.gdshaderinc"
#else
uniform bool local_on = false;
#endif
#ifdef CO_MEADOW
#include "res://shaders/city_coast/hb_meadow.gdshaderinc"
#endif
uniform sampler2D strand : filter_linear_mipmap_anisotropic,repeat_enable;
uniform bool strand_on=false;
uniform sampler2D canopy : filter_linear_mipmap, repeat_disable;
uniform bool canopy_on = false;
uniform sampler2D zone : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_t : filter_linear_mipmap_anisotropic, repeat_enable;      // 按岩层走向扰动的坡壁底色
uniform bool srgb_in = true;
uniform float sea = 2.0;
uniform float pave_dim = 0.0;              // 夜里沙滩 / 铺装 / 浅色岩石压几成（草不压），和城里 city_ground 同一个意思
varying vec3 w;
varying vec3 wn;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}
void fragment() {
	// The interpolated grass normal can turn over a metre. Projecting absolute
	// world positions onto it made a 1,500 m texture jump next to one stair.
	// Use fixed axes for the ground, and a separate wall projection for cliffs.
	mat3 axis=mat3(INV_VIEW_MATRIX);
	HbFace finish=hb_face(w,vec3(0.,1.,0.)*axis,axis,length(VERTEX));
	vec3 land_dx=dFdx(w),land_dy=dFdy(w);
	vec4 z = texture(zone, (w.xz + 2048.0) / 4096.0);
	float n1 = texture(noise, w.xz * 0.011).r;
	float n2 = texture(noise, w.xz * 0.047 + 0.3).r;
	float n3 = texture(noise, w.xz * 0.21 + 0.7).r;
	vec3 n = normalize(wn);
	// 草：两档绿慢慢过渡，和城里草坪同一组颜色（SCN-12）
	float g = z.a * 0.55 + n1 * 0.30 + n2 * 0.15;
	vec3 grass = mix(vec3(0.45, 0.635, 0.33), vec3(0.555, 0.722, 0.385), smoothstep(0.36, 0.60, g));
	if (canopy_on) {
		vec3 forest=texture(canopy,(w.xz+2048.)/4096.).rgb*.92+.19;      // 和 co_far 同样提一层，远近的山坡接得上
		float away=smoothstep(86.,445.,distance(w,CAMERA_POSITION_WORLD));
		grass*=mix(vec3(.92,.97,.93),vec3(1.02,1.02,.98),smoothstep(.25,.68,n2));
		grass=mix(grass,forest,away*.40);
	}
	// 岩壁：横向层理，冷灰偏蓝紫
	vec2 ruv = abs(n.x) > abs(n.z) ? w.zy : w.xy;
	float st = texture(noise, vec2(ruv.x * 0.012, ruv.y * 0.085)).r;
	float st2 = texture(noise, vec2(ruv.x * 0.05, ruv.y * 0.02) + 0.4).r;
	vec3 rock = mix(vec3(0.72, 0.75, 0.82), vec3(0.86, 0.87, 0.90), smoothstep(0.44, 0.50, st));
	rock = mix(rock, vec3(0.88, 0.87, 0.87), smoothstep(0.60, 0.64, st * 0.6 + st2 * 0.4));
	rock *= 0.95 + 0.05 * smoothstep(0.42, 0.5, st2);
	float rk = texture(rock_t, vec2(ruv.x, -ruv.y) / 13.0).r;
	float rk2 = texture(rock_t, vec2(ruv.x, -ruv.y) / 41.0 + 0.3).r;
	rock *= mix(1.0, rk / 0.80, 0.45) * mix(1.0, rk2 / 0.80, 0.25);
	// 沙：浅奶油，近水湿沙深一档
	vec3 sand = mix(vec3(0.86, 0.80, 0.67), vec3(0.88, 0.84, 0.735), smoothstep(0.40, 0.60, n2));
	sand *= 0.985 + 0.02 * smoothstep(0.5, 0.56, texture(noise, vec2(w.x * 0.06, w.z * 0.35)).r);
	sand = mix(sand * vec3(0.80, 0.78, 0.78), sand, smoothstep(sea + 0.40, sea + 0.62, w.y + (n2 - 0.5) * 0.5));
	float pw = fwidth(z.b) * 0.8 + 0.01;
	float pz = (z.b + (n3 - 0.5) * 0.06) * smoothstep(0.74, 0.88, n.y);      // 陡坡上不铺砖：28 度以内才铺（SCN-11，原来 41 度的土坡上也铺满）
	vec3 pave = vec3(0.761, 0.749, 0.725);
	float e = (n2 - 0.5) * 0.5;
	if(hb_stock && finish.distance_m<560.) {
		float cover=1.-smoothstep(220.,560.,finish.distance_m);
		float shore=smoothstep(.44,.55,z.r+e*.5);
		float steep=smoothstep(.39,.55,z.g+e*.6)*(1.-shore);
		float soil=(1.-steep-shore)*(1.-smoothstep(.42,.57,pz));
		// 保留现有海岸线、海拔和地貌权重。不同坡度分别用实测图层对应的岩面、砂和草。
		// SCN-12：只取颜色，不再乘颗粒、不加凹凸，也不撒枯叶
		if(soil*cover>.003) {grass=mix(grass,hb_swatch(finish,24,3.9).rgb,.56*soil*cover);}
		if(steep*cover>.003) {
			HbFace wall=finish;
			bool lateral=abs(n.x)>abs(n.z);
			wall.at=vec2(ruv.x,-ruv.y);
			wall.dx=vec2(lateral?land_dx.z:land_dx.x,-land_dx.y);
			wall.dy=vec2(lateral?land_dy.z:land_dy.x,-land_dy.y);
			rock=mix(rock,hb_swatch(wall,28,7.9).rgb,.40*steep*cover);
		}
		float slabs=smoothstep(.43,.59,pz)*cover;
		if(shore*cover>.003) {sand=mix(sand,hb_swatch(finish,29,3.6).rgb,.50*shore*cover);}
		if(slabs>.003) {pave=mix(pave,hb_swatch(finish,19,3.50).rgb,.88*slabs);}
		float dry=smoothstep(sea+.28,sea+.94,w.y+.31*(n2-.5));
		sand*=.81+.19*dry;
		if (strand_on && shore>.035 && n.y>.59 && finish.distance_m<112.) {
			// Broad ripples remain on the dry sand. Wear is cut away twice:
			// at the wet tideline, and across the beds of unwalked pale sand.
			vec2 shift=vec2(1.514*n1,.646*n2)+vec2(2.441,.826);
			vec2 terrain=(w.xz+shift)/12.8;
			vec4 stamp=textureGrad(strand,terrain,finish.dx/12.8,finish.dy/12.8)-.5;
			float trace=.51+.475*smoothstep(.335,.547,n2);
			float radius=1.-smoothstep(14.,84.,finish.distance_m);
			float press=trace*radius*(.45+dry*.55);
			float along=w.z*5.313+.815*sin(w.x*2.01)+1.754*n3;
			float flute=.023*cos(along)*(.42+.58*dry)*radius;
			float grain=stamp.b*.97*radius+stamp.a*1.064*press+flute;
			sand*=max(.75,1.+.45*grain);
			sand=mix(sand,vec3(.90,.86,.78),clamp(.6*stamp.b,.0,.3)*radius);
			finish.bump+=(finish.u*stamp.r+finish.v*stamp.g)*.40*press*shore;
			finish.grit=mix(finish.grit,.516,shore*(1.-dry));
		}
	}
	vec3 c = mix(grass, rock, smoothstep(0.42, 0.52, z.g + e * 0.6));
	c = mix(c, sand, smoothstep(0.46, 0.54, z.r + e * 0.5));
	// 铺装边上一圈浅色镶边石，草和砖分得干净
	vec3 trim=mix(pave,vec3(.84,.835,.82),.6);
	c = mix(c, trim, smoothstep(0.44 - pw, 0.44 + pw, pz));
	c = mix(c, pave, smoothstep(0.56 - pw, 0.56 + pw, pz));
#ifdef CO_PATH
	// 参道后的陡坎采用错缝石砌挡墙。混合坡顶苔藓和潮湿的深色基脚。
	if (hb_stock && w.x> -582. && w.x< -514. && w.z>1487. && w.z<1498.) {
		float width=smoothstep(-581.,-560.,w.x)*(1.-smoothstep(-525.,-514.,w.x));
		// As the road turns, the lower edge of the embankment moves a few
		// metres towards the sea. Use the same grade break as the height grid.
		float toe=1491.58-1.61*smoothstep(-543.,-536.,w.x)-2.11*smoothstep(-531.,-524.,w.x);
		float bank=smoothstep(toe-.297,toe+.352,w.z)*(1.-smoothstep(1493.86,1495.64,w.z));
		vec2 face=vec2(w.x+.076*w.y+.091*(n3-.5),w.y+.091*(n2-.5));
		vec2 cell=face/vec2(1.362,.742);
		cell.x+=floor(cell.y)*.467;
		float noise_b=fract(sin(dot(floor(cell),vec2(5.34,49.917)))*479.671);
		vec2 edge=abs(fract(cell)-.5);
		float rim=max(max(edge.x,edge.y),(edge.x+edge.y)*.552);
		float aa=clamp((length(finish.dx)+length(finish.dy))*.292,.003,.23);
		float joint=smoothstep(.451-aa,.491+aa,rim);
		float lip=smoothstep(.427-aa,.45+aa,rim)*(1.-joint);
		vec3 block=mix(vec3(.60,.63,.63),vec3(.74,.71,.68),noise_b);
		block*=.90+.10*rk2+.04*n2-.20*joint+.08*lip;
		// An even, dark base course beneath the dressed interlocking stone.
		vec2 course_uv=vec2(w.x,-w.y);
		float layer=smoothstep(.014,.133,w.z-toe);
		vec4 flake=textureGrad(hb_book,vec3(course_uv/2.18,30.),vec2(land_dx.x,-land_dx.y)/2.18,vec2(land_dy.x,-land_dy.y)/2.18);
		block*=clamp(.92+.16*flake.a,.94,1.06)*(.86+.14*layer);
		float vine=smoothstep(10.8,13.84,w.y+(n1-.51)*5.+(n2-.53)*3.66);
		block=mix(block,grass,.924*vine);
		c=mix(c,block,width*bank);
	}
	// 潮见岛的山道。G 通道存净道距离，石板及小径坡向沿用 CO 地势。
	// 同一条中心线还用于离线的步行路线、避树和草簇留白。
	if (hb_stock && abs(w.x+522.)<83. && abs(w.z-1548.)<83.) {
		vec2 spot=(w.xz-vec2(-606.,1464.))/168.;
		float track=(1.-textureLod(rock_t,spot,0.).g)*(255./61.);
		float pixel=clamp(.346*(length(finish.dx)+length(finish.dy)),.007,.8);
		float size=1.322+.049*(n2-.5);
		float worn=track-size+.085*(n3-.5);
		float core=1.-smoothstep(-.061-pixel,.03+pixel,worn);
		float slope_mask=smoothstep(.38,.687,n.y);
		float hem=slope_mask*(1.-smoothstep(.207-pixel,.292+pixel,worn));
		float landing=smoothstep(1482.,1487.,w.z)*(1.-smoothstep(1490.,1492.3,w.z));
		hem*=1.-landing*smoothstep(.676,1.,1.-n.y);
		float near_walk=1.-smoothstep(69.,179.,finish.distance_m);
		vec3 slate=vec3(.70,.70,.70);
		vec3 sandwalk=vec3(.84,.79,.68);
		if (hem>.0) {
			vec2 wu=w.xz/vec2(.913,.601);
			wu.x+=.5*mod(floor(wu.y),2.);
			vec2 mortar=abs(fract(wu)-.5);
			float groove=smoothstep(.476-pixel*.38,.49+pixel*.48,max(mortar.x,mortar.y));
			float wash=sin(dot(floor(wu),vec2(37.15,67.47)));
			slate*=.98+.04*n1+near_walk*(.02*wash-.12*groove);
			sandwalk*=.97+.04*n2+.02*n3;
			float stone=1.-smoothstep(.84,1.04,track+.24*(n2-.53));
			float row=step(w.z,1503.)+step(1586.,w.z);
			float bed=mix(stone*.56,1.,clamp(row,0.,1.));
			slate=mix(slate,hb_swatch(finish,30,2.423).rgb,.30*near_walk*hem);
			float landing_mix=landing*hem;
			vec3 landing_rock=vec3(.70,.69,.67)*(.97+.04*n1+.03*wash-.12*groove);
			slate=mix(slate,landing_rock,.71*landing_mix);
			vec3 chalk=mix(sandwalk,slate+vec3(.124,.102,.075),bed);
			vec3 trimside=mix(slate*vec3(.90,.92,.97),slate,1.-near_walk);
			trimside+=.06*(1.-smoothstep(.01,.049+pixel,abs(worn-.035)));
			c=mix(c,mix(trimside,chalk,core),hem);
		}
	}
#endif
#ifdef CO_QUAY
	// 東岸の護岸。The original height samples drop from y=6 to the sea
	// over one 2m cell. Project courses along the wall, never top-down lawn UVs.
	if (hb_stock && w.x>1056. && w.x<1071. && abs(w.z)<923. && w.y<6.72 && n.x>.37) {
		float edge=smoothstep(.37,.78,n.x)*(1.-smoothstep(847.,923.,abs(w.z)));
		vec2 quay=vec2(w.z,-w.y);
		vec2 d1=dFdx(quay),d2=dFdy(quay);
		vec2 px=max(vec2(.001),abs(d1)+abs(d2));
		vec2 courses=quay/vec2(1.174,.463);
		courses.x+=.5*mod(floor(courses.y),2.);
		vec2 lines=1.-smoothstep(vec2(.011,.023),vec2(.02,.042)+px,abs(fract(courses)-.5));
		float seam=max(lines.x,lines.y)*(1.-smoothstep(.036,.27,max(px.x,px.y)));
		vec3 granite=textureGrad(hb_book,vec3(quay/3.34,30.),d1/3.34,d2/3.34).rgb;
		vec3 lip=textureGrad(hb_book,vec3(quay/3.74,10.),d1/3.74,d2/3.74).rgb;
		granite=mix(granite,vec3(.70,.72,.74),.50)*(.995+.03*sin(floor(courses.x+.5)+3.*floor(courses.y+.5))-.14*seam);
		float row=abs(fract((w.z+3.)*.05)-.5);
		float joint=1.-smoothstep(.014,.021+px.x*.04,row);
		float cap=max(smoothstep(5.44,5.51,w.y),joint);
		float drip=textureGrad(noise,quay*vec2(.25,.059),d1*vec2(.25,.059),d2*vec2(.25,.059)).r;
		vec3 face=mix(granite,mix(lip,vec3(.725,.742,.725),.34),cap);
		face*=.97+.05*drip-.12*(1.-smoothstep(.018,.036+px.y,abs(w.y-5.495)));
		float damp=1.-smoothstep(sea+.054,sea+.563,w.y+.59*(drip-.5));
		face=mix(face,face*vec3(.62,.80,.80),damp);
		c=mix(c,face,edge);
	}
#endif
	// 水下：往海水色收
	c = mix(c, vec3(0.36, 0.72, 0.74), (1.-smoothstep(sea - 2.5,sea,w.y)) * 0.7);
	hb_solar_cut=0.;
#ifdef CO_MEADOW
	if(local_on && abs(abs(w.x)-835.)<111. && abs(w.z-1024.)<55. && n.y>.67) {
		vec2 q=w.xz;
		vec3 paths=meadow_paths(q);
		float aa=clamp(.38*(length(finish.dx)+length(finish.dy)),.006,.86);
		vec4 sprig=textureGrad(noise,q*.812,finish.dx*.812,finish.dy*.812);
		float tuft=clamp(.5+.60*(n3-.5)+.42*(sprig.r-.5),.02,.98);      // SCN-12：花簇只留大块，单株的碎点交给花模型
		vec4 bed=meadow_paint(q,paths,vec3(n1,n2,tuft),finish.distance_m,aa);
		if(hb_stock && finish.distance_m<57.) {
			vec4 blades=hb_swatch(finish,24,1.64);
			float fine=bed.a*(1.-smoothstep(28.,57.,finish.distance_m));
			bed.rgb*=1.+clamp((blades.a-.5)*.7,-.12,.12)*fine;
		}
		float edge=min(paths.x,paths.y);
		float walk=1.-smoothstep(.03-aa,.176+aa,edge);
		bool deck=q.x<0.;
		vec3 trail=deck?vec3(.633,.47,.339):vec3(.926,.798,.592);
		// 两处园路。菖蒲园铺冷杉色木板，瑠璃丘用浅砾石和青石压边。
		if(walk>0.) {
			float close=1.-smoothstep(24.,96.,finish.distance_m);
			if(hb_stock && !deck) {trail=mix(trail,hb_swatch(finish,26,2.42).rgb,.24*close*walk);}
			float trim=1.-smoothstep(.151-aa,.241+aa,abs(edge-.021));
			if(deck) {
				vec2 away=abs(vec2(abs(q.x)-835.,q.y-1024.));
				bool across=paths.x<paths.y || (away.y>24. && away.x<81.);
				float along=across?q.x:q.y;
				float plank=along/.284;
				// 木纹横过栈道。换向时连切线也一起旋转，避免原图上的横缝叠出格子。
				HbFace wood=finish;
				if(across) {
					wood.at=finish.at.yx;
					wood.dx=finish.dx.yx;
					wood.dy=finish.dy.yx;
					wood.u=finish.v;
					wood.v=finish.u;
				}
				wood.at.x+=fract(floor(plank+.5)*.731)*4.2;
				hb_dress(wood,trail,33,2.346,.372,.89*close*walk);
				finish.grit=wood.grit;
				finish.bump=wood.bump;
				float grain=abs(fract(plank)-.5);
				float cut=1.-smoothstep(.012,.033+aa*1.3,grain);
				float pin=length(vec2(grain*.296-.049,edge+.261));
				float studs=1.-smoothstep(.009,.014+aa,pin);
				float bevel=1.-smoothstep(.009,.022+aa,abs(grain-.052));
				trail*=1.+(.094*sin(floor(plank+.5)*3.527)-.30*cut+.08*bevel)*close;
				trail=mix(trail,vec3(.432,.301,.239),trim*.91);
				trail=mix(trail,vec3(.927,.782,.524),studs*close);
			}else{
				vec2 seg=abs(vec2(abs(q.x)-835.,q.y-1024.));
				bool across=paths.x<paths.y || (seg.y>24. && seg.x<81.);
				float paver=(across?q.x:q.y)*1.596;
				float inset=abs(fract(paver)-.5);
				float joint=1.-smoothstep(.012,.022+aa,inset);
				float shade=.92+.132*fract(.54*floor(paver+.5))-.14*close*joint;
				trail*=.96+n3*.03+sprig.r*.05;
				trail=mix(trail,vec3(.70,.71,.72)*shade,trim*(.857+n2*.119));
				trail+=vec3(.07,.07,.06)*(1.-smoothstep(.017,.034+aa,abs(edge+.103)))*close;
			}
			trail*=.913+.086*smoothstep(.03,.091+aa,abs(edge+.167));
		}
		c=mix(c,mix(bed.rgb,trail,walk),bed.a);
	}
	if(local_on && w.x< -936. && w.x> -1156. && w.z>967. && w.z<1044. && n.y>.73) {
		float dirt=winds_path(w.xz)+.244*(n3-.56);
		float edge=1.84+.309*(n2-.5);
		float aa=clamp(.38*(length(finish.dx)+length(finish.dy)),.006,.85);
		float extent=smoothstep(-1156.,-1142.,w.x)*(1.-smoothstep(-943.,-936.,w.x));
		float walk=extent*(1.-smoothstep(edge-aa,edge+.557+aa,dirt));
		vec3 trail=vec3(.827,.696,.479)*(.97+.04*n1+.03*n3);
		if(hb_stock && walk>.003) {trail=mix(trail,hb_swatch(finish,26,1.78).rgb,.27*walk);}
		trail*=1.-.162*(1.-smoothstep(.97,.998,abs(dirt-1.687)))*smoothstep(.59,.914,dirt);
		c=mix(c,trail,walk);
	}
#endif
	float pool=0.;
#ifdef CO_HAMA
	if(local_on && w.z>956. && w.z<1198. && abs(w.x)<766.) {
		// 地面三角形在横坡内侧会比路面高几厘米。和上层共用世界米坐标，交错处不闪回浅砖。
		if(w.z>1000. && w.z<1085.1 && abs(w.x)<716. && n.y>.81) {
			hama_causeway(c,finish,w.xz,finish.dx,finish.dy);
		}
		if (w.z>1095. && w.z<1104.3 && abs(w.x)<710. && n.y>.754) {
			// 蓝灰切石包边，浅土和细砾铺地。边界用真实距离抗锯齿，不在远处画碎缝。
			float walk=1099.65+1.12*sin(w.x*.063)+.49*sin(w.x*.131+1.26);
			float strip=abs(w.z-walk);
			float width=1.423+.163*sin(w.x*.125);
			float edge=strip-width;
			float end=smoothstep(9.4,13.,abs(mod(w.x+120.,240.)-120.));
			float fine=1.-smoothstep(35.,91.,finish.distance_m);
			float aa=clamp(.37*(length(finish.dx)+length(finish.dy)),.004,.43);
			float cover=end*(1.-smoothstep(.156-aa,.243+aa,edge+.19*(n3-.48)));
			vec3 trail=vec3(.84,.79,.68)*(.97+.04*n1+.02*n2);
			float track=smoothstep(.33,.72,strip)*(1.-smoothstep(.73,1.24,strip));
			trail*=.942+.073*track;
			if(hb_stock && cover>.003) {trail=mix(trail,hb_swatch(finish,26,2.83).rgb,.20*cover);}
			float step_at=w.x/.692+step(w.z,walk)*.45;
			float mortar=abs(fract(step_at)-.5)*.692;
			float groove=(1.-smoothstep(.003,.011+aa,mortar))*fine;
			vec3 border=mix(vec3(.70,.72,.74),pave,.39);
			border*=.97+.05*fract(floor(step_at+.5)*.546);
			border*=1.-.22*groove;
			border+=vec3(.05,.05,.045)*(1.-smoothstep(.011,.028+aa,abs(edge+.075)))*fine;
			trail=mix(trail,border,1.-smoothstep(.074-aa,.092+aa,abs(edge)));
			c=mix(c,trail,cover);
		}
		float shade;
		pool=hama_shade(c,finish,w,shade);
		hb_solar_cut=shade;
	}
#endif
	c *= 1.0 - pave_dim * smoothstep(0.40, 0.47, min(c.r, min(c.g, c.b)));
	ALBEDO = srgb_in ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;      // 和 city_ground 一样亮，兼容档不再另压一成
	EMISSION=ALBEDO*pool*vec3(.69,.394,.157);
	NORMAL=hb_polish(NORMAL,finish);
	ROUGHNESS = finish.grit;
	SPECULAR = 0.0;
	HB_CAP
}
