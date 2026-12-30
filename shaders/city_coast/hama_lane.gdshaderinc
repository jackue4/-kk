// 浜町。沿用 CO 原来的两米地势和横巷边界。不参与游戏查询。
// 低频照明分两行，东西各自向外多烘 8 米，跨行的取样也按世界坐标重新落行。
uniform sampler2D court_map : filter_linear, repeat_disable;
uniform bool local_on=false;
uniform vec4 local_sun=vec4(.4,.8,.44,380.);
uniform vec2 local_weather=vec2(0.);
vec4 hama_field(vec2 p) {
	float band=step(0.,p.x);
	vec2 at=vec2((p.x+776.-band*768.)/784.,clamp((p.y-952.)/512.,.002,.498)+band*.5);
	return textureLod(court_map,at,0.);
}
float hama_height(vec2 p,vec2 dir,float dy,float d) {
	return smoothstep(-.65,.62,14.*hama_field(p+dir*d).g-dy*d);
}
float hama_shade(inout vec3 ink, inout HbFace face,vec3 pos,out float light_cut) {
	vec2 p=pos.xz;
	vec4 mask=hama_field(p);
	float zone=(1.-smoothstep(744.,766.,abs(p.x)))*smoothstep(956.,969.,p.y)*(1.-smoothstep(1182.,1198.,p.y));
	float direct=(1.-local_weather.x)*(1.-.59*local_weather.y);
	float distant=mix(1.,smoothstep(.72,1.,face.distance_m/max(2.,local_sun.w)),step(1.,local_sun.w));
	light_cut=0.;
	if(direct>.01 && distant>.001 && p.y<1178.) {
		float length_xz=max(.008,length(local_sun.xz));
		vec2 dir=local_sun.xz/length_xz;
		float rise=max(.08,local_sun.y)/length_xz;
		float shadow=hama_height(p,dir,rise,1.87);
		shadow=max(shadow,hama_height(p,dir,rise,4.3));
		shadow=max(shadow,hama_height(p,dir,rise,7.35));
		if(rise<1.18) {
			shadow=max(shadow,hama_height(p,dir,rise,11.4));
			shadow=max(shadow,hama_height(p,dir,rise,16.5));
		}
		float tree=hama_field(p+dir*min(20.,4.75/rise)).b;
		light_cut=zone*direct*distant*max(shadow*.953,.88*smoothstep(.16,.84,tree));
	}
	// 门口留暖色漫反射。全局主光之外独立保留树根、下水道和墙脚的蓝灰接触色。
	ink*=mix(vec3(1.),vec3(.80,.84,.90),mask.r*zone);
	ink*=1.-.129*local_weather.y*zone;
	return .60*mask.a*zone*local_weather.x;      // SCN-12：地面调亮了，门灯份额压回来
}
uniform sampler2D seals : filter_linear_mipmap_anisotropic, repeat_disable;
float hm_stroke(float d,float half_w,float pixel) {
	return clamp(min(.5+(half_w-abs(d))/pixel,2.*half_w/pixel),0.,1.);      // 比像素细的线按宽度淡掉
}
vec3 hm_stamp(vec2 uv,vec2 at,vec2 dx,vec2 dy) {
	return textureGrad(seals,(at+clamp(uv+.5,vec2(.015),vec2(.985)))*.5,dx*.5,dy*.5).rgb;
}
void hama_causeway(inout vec3 ink, inout HbFace face,vec2 p,vec2 gx,vec2 gy) {
	float x=p.x;
	float z=p.y;
	float section=mod(x,240.);
	float end=min(section,240.-section);
	if(end<5.001 || abs(x)>715. || z<1000.39 || z>1085.01) { return; }
	int row=z<1018.4?0:(z<1046.4?1:2);
	float side=z-(1004.4+float(row)*28.);
	float h=abs(side);
	bool market=x>=13.99 && x<=90.01;
	bool court=market && z>=1064.39 && z<=1077.51;
	bool path= z>=1077.5;
	if(x>15. && x<85. && z>1085.-4.1*clamp(min((x-15.)/5.,(85.-x)/5.),0.,1.)) { return; }
	if(h>4.009 && !(court || path)) { return; }
	face.at=p;
	face.dx=gx;
	face.dy=gy;
	face.bump=vec3(0.);
	face.grit=.92;
	float px=min(1.,.001+length(vec2(gx.x,gy.x)));
	float pz=min(1.,.001+length(vec2(gx.y,gy.y)));
	float pix=max(px,pz);
	if(row<2) {
		// 沥青慢行巷，路边彩色走带。边线在路口退让，东西各有一个车行方向。
		// SCN-12：沥青和漆都是干净的，没有磨损、深带
		bool rust=(row==0);
		float run=smoothstep(6.1,9.4,end);
		ink=hb_stock?hb_swatch(face,rust?1:0,4.73).rgb:vec3(.459,.467,.49);
		float edge=smoothstep(2.39-pz*.5,2.39+pz*.5,h);
		if(edge>0.) {
			vec3 curb=rust ? vec3(.76,.49,.43):vec3(.43,.61,.56);
			float blocks=mod(section+float(row)*7.5,16.);
			float join=smoothstep(2.,2.+px,blocks)*(1.-smoothstep(13.,13.+px,blocks));
			ink=mix(ink,curb,edge*(.43+.46*join)*run);
		}
		float line=hm_stroke(h-2.39,.055,pz)*run;
		float bar=hm_stroke(end-9.85,.121,px)*(1.-step(2.36,h))*step(.04,side*(section<120. ? 1.:-1.));
		if(end<20. && abs(end-15.1)<2. && pix<.426) {
			float dir=section<120. ? 1.:-1.;
			vec2 xy=vec2(-side*dir-1.141,(end-15.1)*-1.);
			if(abs(xy.x)<.59 && abs(xy.y)<1.7) {
				vec2 scale=vec2(1.18,-3.4);
				// 垂直阅读顺序，朝出巷方向。
				bar=max(bar,hm_stamp(xy/scale,vec2(1.),-dir*gx.yx/scale,-dir*gy.yx/scale).r);
			}
		}
		ink=mix(ink,vec3(.885,.89,.885),max(line,bar));
		vec2 lid=vec2(mod(section+3.6,40.)-20.,side+.35);
		if(abs(lid.x)<.5 && abs(lid.y)<.5) {
			float alpha=hm_stroke(length(lid),.391,pix);
			ink=mix(ink,.18+.75*hm_stamp(lid/.805,vec2(0.),gx/.805,gy/.805),alpha);
		}
	} else {
		// 站前步道与广场。勾缝石、素烧陶板、盲道，正对站台的四道黄铜方位章。
		float edge=path?z-1077.5:h;
		float guide=path? abs(p.y-1079.49):abs(h-2.77);
		float tx=mod(x-4.+10.,20.)-10.;
		float axis=mod(tx+20.,20.)-10.;
		float access=mod(x+13.,20.)-10.;
		if(court) {
			guide=abs(access);
			edge=abs(tx)*.367;
		}
		if(x>15. && x<89. && z>=1063.13 && z<1079.57) { guide=min(guide,abs(access)); }
		float tile=hm_stroke(guide,.15,pix);
		float band=hm_stroke(edge-2.36,.105,pix);
		float bands=hm_stroke(edge-2.36,.196,pix);
		// SCN-12：里侧浅石板、外侧浅桃色砖，一个像素只取一层；换料处压一条浅灰收边
		bool brick=edge>2.36;
		ink=brick?vec3(.796,.62,.54):vec3(.761,.749,.725);
		if(hb_stock) {ink=hb_swatch(face,brick?17:(court?20:(path?16:18)),brick?2.58:(court?3.62:3.16)).rgb;}
		ink=mix(ink,vec3(.62,.60,.59),bands);
		ink=mix(ink,vec3(.84,.835,.81),band);
		float rib=1.-smoothstep(.021,.089,pix);
		vec2 dotgrid=(fract(p*vec2(16.,16.))-.5);
		float dots=hm_stroke(length(dotgrid),.256,.114+pix*16.);
		float joint=hm_stroke(fract((court ? z:x)/.30)-.5,.018,.04+pix/.30);
		vec3 blind=vec3(.93,.745,.27)*(1.-(.10*(1.-dots)+.08*joint)*rib);
		ink=mix(ink,blind,tile);
		vec2 crest=vec2(axis,z-1070.5);
		if(court && abs(crest.x)<2.43 && abs(crest.y)<2.43) {
			float r=length(crest);
			float rim=hm_stroke(r-2.14,.064,pix)+hm_stroke(r-1.86,.102,pix);
			float brass=hm_stroke(r,1.69,pix);
			vec3 laid=hm_stamp(crest/3.46,vec2(1.,0.),gx/3.46,gy/3.46);
			ink=mix(ink,vec3(.70,.54,.36),min(rim,1.));
			ink=mix(ink,laid,brass*.90);
		}
	}
	if(h>=3.64 && !court && !path) {
		float gap=mod(x+4.,8.)-4.;
		vec3 gutter=vec3(.66,.665,.675);
		gutter*=1.-.12*hm_stroke(mod(x,.875)-.4375,.009,px)*(1.-smoothstep(.02,.06,px));
		gutter*=1.-.30*hm_stroke(h-3.681,.024,pz);
		if(abs(gap)<.41) {
			vec2 opening=vec2(gap,h-3.84);
			vec2 dims=vec2(.636,.274);
			vec3 grille=.25+.70*hm_stamp(opening/dims,vec2(0.,1.),gx/dims,gy/dims);
			gutter=mix(gutter,grille,hm_stroke(opening.x,.314,px)*hm_stroke(opening.y,.137,pz));
		}
		ink=mix(ink,gutter,smoothstep(3.64-pz*.5,3.64+pz*.5,h));
	}
}
