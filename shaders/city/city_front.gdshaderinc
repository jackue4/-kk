// CL-01 沿街店面 / 窗户的手绘贴图（_tasks/city_life/front.py 画的，scripts/city_life/cl_life.gd 载好后经 city_mood 灌给所有楼体材质）。
// city_bldg.gdshader 和 city_bldg.gdshaderinc 共用这一份；没载好（front_on = 0）就走原来算出来的花纹。
// 16 层：0~11 店面，12~13 墙上的窗（每层 4 × 2 格），14 横向带窗，15 幕墙一格；A = 玻璃 / 店里（跟天色走、夜里亮灯），0 = 窗框和墙
#ifdef HB_LITE
uniform sampler2DArray front_t : filter_linear_mipmap, repeat_disable;
#else
uniform sampler2DArray front_t : filter_linear_mipmap_anisotropic, repeat_disable;
#endif
uniform float front_on = 0.0;
uniform float front_glow = 0.18;          // 白天店里自己的亮度（背阴的街上也看得清橱窗）

// Use the same integral address as retail.py even with half-float building data.
// Each side is divided from one corner to the other. Opposite sides read left to right.
void hb_trade(inout vec4 result,int owner,vec4 bounds,vec2 p, vec2 n) {
	bool ew=abs(n.x)>.5;
	bool minus=(ew?n.x:n.y)<0.;
	int side=(ew?0:2)+(minus?1:0);
	float width=ew?bounds.w-bounds.y:bounds.z-bounds.x;
	if(width>=2.){
		float a=ew?p.y-bounds.y:p.x-bounds.x;
		if(ew==minus){a=width-a;}
		float count=max(1.,floor(width/7.8+.5));
		float span=clamp(a*count/width,.0,count-.0001);
		int index=(owner*29+side*17+int(span)*7+side*owner*3)%120;
		result=vec4(fract(span),(float(index%12)+.5)/12.,(float(index/12)+.5)/10.,width/count);
	}
}

// SCN-11：每格店面自己的地坪，比整栋楼的店面底边（base + 1）高多少米；坡上的楼一格一格往上错，门不再埋进人行道。
// head = 楼表第三格 (起始行, 能拆, 行内序号, 这栋楼最多抬多少)；一个像素存四格，四边按 hb_trade 的顺序首尾相接（_tasks/harbor/retail.py 烘）
// 店面层高（SCN-11）：招牌顶对齐上一条楼板线，坡上的店面在 0.75~1.15 倍层高之间伸缩；再高出来的留一条实墙
float hb_shop_h(float sill,float fh) {
	return min(fh*ceil(sill/fh+.75)-sill,fh*1.15);
}

// 像素落在店面哪里：0~1 店面自下而上，-1 以下 = 店面底下的石头墙脚（-1 再减去离店面底边几米），2 = 招牌到上一条楼板线之间的实墙，9 = 不在店面里
float hb_shop_v(float v,float sill,float fh) {
	float high=hb_shop_h(sill,fh);
	float at=v-sill;
	if(sill>.05){
		if(at<0.){return at-1.;}
		if(at>=high){return v<fh*ceil(sill/fh+.75)-.02?2.:9.;}
	}
	return at<high?clamp(at/high,0.,.9999):9.;
}

float hb_sill(sampler2D tab,vec4 head,vec4 bounds,vec2 p,vec2 n) {
	bool ew=abs(n.x)>.5;
	bool minus=(ew?n.x:n.y)<0.;
	vec2 wide=vec2(bounds.w-bounds.y,bounds.z-bounds.x);
	float width=ew?wide.x:wide.y;
	if(width<2.){return 0.;}
	vec2 count=max(vec2(1.),floor(wide/7.8+.5));
	float a=ew?p.y-bounds.y:p.x-bounds.x;
	if(ew==minus){a=width-a;}
	float c=ew?count.x:count.y;
	int at=int(head.b+.5)+int(clamp(a*c/width,.0,c-.0001));
	if(!ew){at+=int(count.x+.5)*2;}
	if(minus){at+=int(c+.5);}
	vec4 t=texelFetch(tab,ivec2((at/4)%256,int(head.r+.5)+at/1024),0);
	int k=at%4;
	return k==0?t.r:(k==1?t.g:(k==2?t.b:t.a));
}

// 16..23 是按每页 2 × 8 排的灯箱。导数连续，偏移半个字边使裁切时不串色。
vec3 hb_letter(int k,float sx,float sy,vec2 dx,vec2 dy) {
	vec2 grid=vec2(2.,8.);
	vec2 cell=vec2(float(k%2),float((k%16)/2));
	vec2 f=clamp(1.-vec2(sx,sy),vec2(.006,.043),vec2(.994,.957));
	vec2 d=vec2(1.017,3.45)/grid;
	return textureGrad(front_t,vec3((cell+f)/grid,16.+float(k/16)),dx*d,dy*d).rgb;
}

// 一层里 4 × 2 格中的一格；f = 格内坐标（x 从左到右、y 从上到下）
vec4 front_cell(int layer, int i, vec2 f, vec2 dx, vec2 dy) {
	vec2 c = vec2(float(i % 4), float(i / 4));
	return textureGrad(front_t, vec3((c + clamp(f, vec2(0.006), vec2(0.994))) / vec2(4.0, 2.0), float(layer)), dx / vec2(4.0, 2.0), dy / vec2(4.0, 2.0));
}

// 夜里这一格窗亮多少（12-16 重做：原来三五格一组、一样亮，黄蓝两色连成大块，像迷彩）。返回 0 灭 ~ 1 最亮，lh = 这格的随机数（挑灯色用）。
// 一栋楼里五分之一的楼层在加班（亮得多），其余零星几扇；每扇亮度不一，大多是暗暗的一点，少数很亮。
// u = 横向米、w = 一格多宽、px = 一个像素盖多少米：一格不到两三个像素时换成四格一段，再远取平均，不闪
float win_hash(float c, float fi, float seed) { return fract(sin(dot(vec3(c, fi, seed * 91.7), vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float win_one(float h, float a) { float b = fract(h * 373.7); return step(h, a) * mix(0.22, 1.0, b * b); }
float win_lamp(float u, float w, float fi, float seed, float amount, float px, out float lh) {
	lh = win_hash(floor(u / w), fi, seed);
	if (amount < 0.001) {
		return 0.0;
	}
	float a = amount * mix(0.55, 2.4, step(0.80, win_hash(7.0, fi, seed + 0.37)));
	float k1 = smoothstep(0.30, 0.75, px / w);
	float k2 = smoothstep(0.35, 1.0, px / min(4.0 * w, 3.6));
	float near = win_one(lh, a);
	float mid = win_one(win_hash(floor(u / (4.0 * w)), fi, seed + 0.11), a) * 0.75;
	return mix(mix(near, mid, k1), amount * 0.40, k2);
}

// 灯在天花板上：一扇窗里上面亮、往下暗，不是一整块平的颜色
float win_fall(float y) { return mix(0.30, 1.0, smoothstep(0.05, 0.95, y)); }

// 玻璃跟着时辰的颜色走（m_glass_flat 白天约 0.62, 0.74, 0.90）；lh = 亮不亮灯的随机数
void front_put(vec4 t, vec4 flat_c, float lit, vec3 lamp, float win_glow, float day_glow, float k, inout vec3 alb, inout vec3 emit) {
	t.a = clamp((t.a - 0.2) / 0.8, 0.0, 1.0);          // 图里 A 最低留了 0.2
	vec3 day = t.rgb;
	float lum = dot(t.rgb, vec3(0.30, 0.59, 0.11));
	// lamp = 0：店面，保留橱窗自己的颜色（只压暗一点、带点暖）；否则是楼上的窗，按灯色染
	vec3 room = lamp.r < 0.01 ? t.rgb * vec3(0.86, 0.78, 0.68) : mix(lamp * (0.30 + 0.70 * lum), t.rgb * lamp, 0.45);
	float on = lit * t.a;
	// Daylight reflections belong on top of the interior artwork. Solid frame pixels keep their paint.
	if (lamp.r >= 0.01) {
		// SCN-12：窗里透出的颜色跟着玻璃色，白天提亮、夜里和原来一样；深色窗框也混进一半玻璃色，不留黑框。
		day *= mix(vec3(1.0), clamp(flat_c.rgb / vec3(0.62, 0.74, 0.90), vec3(0.25), vec3(1.25)) * (vec3(.605,.70,.714)+vec3(.75,.41,.325)*flat_c.rgb), t.a * flat_c.a);
		day = mix(day,alb,.55+(.29-.46*on)*smoothstep(.02,.58,t.a));
	} else {
		day = vec3(.12,.14,.17)*(1.-lit)+.80*day;      // 店面照橱窗自己的颜色，白天暗处垫一点蓝灰
	}
	alb = mix(alb, mix(day, room, 0.85 * on), k);
	emit = mix(emit, pow(room, vec3(2.2)) * win_glow * on + pow(day, vec3(2.2)) * day_glow * t.a * (1.0 - on), k);
}
