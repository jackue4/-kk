// CU-01 涩谷全城升级 · 高楼的新画法（樱丘街区那种质感搬到全城的楼上）。
// city_bldg.gdshader（完整楼）和 city_bldg.gdshaderinc（DK 体素块 / 挨过打的楼）在同样的位置调这几个函数，两边画出来一样、接得上。
// 只用位置、法线、楼号（楼表），不用顶点 UV / 顶点色，所以 DK 体素四边形也能照画。
// cu_on = 0（没载好贴图、或 --city-up=off）时完全是原来的画法。
// 做了什么（负责人 12-17：「之前搭建的高楼大厦贴图不够好看，你新做的这批材质质感就很好」）：
//   1. 墙面贴图层：石材挂板 / 预制板 / 面砖 / 铝板 / ALC 板 / 清水混凝土（_tasks/city_up/tex_skin.py 画的 cu_skin），乘在楼的固有色上
//   2. 三段式：高楼底下 2~3 层换成石材裙楼、楼顶一圈女儿墙 + 压顶亮边、很高的楼每十几层一道设备层百叶（点缀色）
//   3. 每栋楼一个点缀色（设备层、竖向装饰条、压顶），玻璃按楼分色调、从下往上由深到浅（画出来的天光渐变，不是反射）
//   4. 墙脚一圈暗（落地感）、每个朝向的面深浅差一点
uniform sampler2DArray cu_t : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cu_on = 0.0;

float cu_h1(float n) { return fract(sin(n * 91.3458) * 47453.5453); }

// 每层贴图多少米一张（和 tex_skin.py 的 SPAN 一致）
float cu_span(int l) {
	if (l == 2) { return 3.0; }
	if (l == 3 || l == 4 || l == 5) { return 4.8; }
	if (l == 6) { return 3.6; }
	if (l == 7) { return 8.0; }
	return 6.0;
}

// 0 石材 1 预制板 2 面砖 3 铝板 4 ALC 5 百叶 6 清水混凝土 7 屋面
vec3 cu_tex(int l, float u, float v) {
	if(hb_stock){return vec3(1.);}
	float s = cu_span(l);
	return texture(cu_t, vec3(u / s, -v / s, float(l))).rgb * 1.06;
}

// 这栋楼的墙面用哪层：玻璃幕墙 / 格栅楼的不透明部分是铝板或石材，实墙楼在石材 / 面砖 / 预制板 / ALC / 清水混凝土里挑
int cu_layer(int style, float seed) {
	float h = cu_h1(seed * 13.1 + 2.0);
	if (style == 0) { return h < 0.6 ? 3 : 0; }
	if (style == 4) { return 3; }
	if (style == 2) { return h < 0.3 ? 1 : (h < 0.55 ? 3 : (h < 0.8 ? 2 : 6)); }
	return h < 0.22 ? 0 : (h < 0.44 ? 2 : (h < 0.62 ? 1 : (h < 0.8 ? 4 : 6)));
}

// 点缀色：动画里城市常见的那几种（青绿、珊瑚红、芥末黄、藏青、砖红、薄荷）
vec3 cu_accent(float seed) {
	float h = cu_h1(seed * 7.7 + 5.0);
	if (h < 0.17) { return vec3(0.22, 0.60, 0.64); }
	if (h < 0.33) { return vec3(0.92, 0.46, 0.38); }
	if (h < 0.50) { return vec3(0.93, 0.74, 0.30); }
	if (h < 0.67) { return vec3(0.22, 0.30, 0.52); }
	if (h < 0.83) { return vec3(0.68, 0.30, 0.25); }
	return vec3(0.50, 0.78, 0.66);
}

// 玻璃色调（按楼分）：五种都是蓝，深浅差一点（12-17 第一版有青绿和灰绿，整片楼发绿，去掉；SCN-12 去掉发灰的银和古铜）
vec3 cu_glass_hue(float seed) {
	float h = cu_h1(seed * 3.3 + 9.0);
	vec3 c = h < 0.32 ? vec3(0.56, 0.70, 0.93) : (h < 0.56 ? vec3(0.48, 0.62, 0.86) : (h < 0.76 ? vec3(0.52, 0.72, 0.92) : (h < 0.9 ? vec3(0.62, 0.75, 0.92) : vec3(0.55, 0.71, 0.90))));
	return c / vec3(0.62, 0.70, 0.86);
}

// 裙楼有几层（0 = 不做）：30 米以上的楼七成做 2~3 层
float cu_podium(float H, float seed) {
	return (H > 30.0 && cu_h1(seed * 5.9 + 1.0) < 0.7) ? (cu_h1(seed * 2.3) < 0.5 ? 2.0 : 3.0) : 0.0;
}

// 设备层：60 米以上的玻璃 / 格栅楼，每 m 层一道（返回 1 = 这层是设备层）
float cu_mech(int style, float H, float fi, float seed) {
	if (H < 60.0 || (style != 0 && style != 4)) { return 0.0; }
	float m = floor(mix(10.0, 16.0, cu_h1(seed * 4.1)));
	return (fi > 3.5 && mod(fi, m) > m - 1.5) ? 1.0 : 0.0;
}

// ---- 1. 上色前：改样式（裙楼）、固有色乘墙面贴图；col0 = 原来的固有色（玻璃色调还用它）----
// 同一个楼号的完好网格、裁切面和 DK 四边形使用同一选材，再由楼层确定石材裙座。
void hb_skin(inout HbFace finish, inout vec3 c, float seed, float height_m, int style, float floor_no) {
	if(!hb_stock || cu_on<.5) {return;}
	int key=int(mod(floor(seed*255.+.5)*11.+float(style)*5.,16.));
	int slot=hb_facing(key);
	if(style==0 || style==4) {slot=key<8?11:54;}
	if(style==2 && key>9) {slot=key<13?4:9;}
	if(floor_no<cu_podium(height_m,seed)-.5 && height_m>15.) {
		slot=key<10 ? 12 : (key<14 ? 50 : 14);      // SCN-12：裙座不用黑石材
	}
	if(height_m<21. && floor_no>=1.) {
		if(key<5){slot=5;}
		else if(key<9){slot=6;}
		else if(key==15){slot=49;}
	}
	float amount=slot==5 || slot==6 ? .86 : (slot==8 ? .6 : .68);
	hb_dress(finish,c,slot,hb_course(slot),amount,1.);
}

void cu_pre(float seed, float H, float u, float v, float fi, inout int style, inout vec3 col, out vec3 col0, out vec4 gflat, vec4 glass_flat) {
	col0 = col;
	gflat = glass_flat;
	if (cu_on < 0.5) { return; }
	float pod = cu_podium(H, seed);
	if (fi >= 0.5 && fi < pod - 0.5) {
		style = 1;
		col = mix(col0, vec3(0.86, 0.82, 0.76), 0.55) * 0.96;      // 裙楼：偏暖的浅石色
	}
	int l = (fi < pod - 0.5) ? 0 : cu_layer(style, seed);
	col *= cu_tex(l, u, v);
	// 玻璃：这栋楼的色调 × 从下往上由深变浅（每层一点深浅差）
	float hf = clamp(v / max(H, 12.0), 0.0, 1.0);
	float fl = cu_h1(fi * 1.7 + seed * 31.0);
	gflat.rgb = glass_flat.rgb * mix(vec3(1.0), cu_glass_hue(seed), 0.85) * mix(0.92, 1.10, pow(hf, 0.8)) * mix(0.95, 1.05, fl);
}

// ---- 2. 上色后：设备层百叶、女儿墙和压顶、墙脚暗、面的深浅 ----
void cu_post(float seed, float H, int style0, vec3 col0, vec3 n, float u, float v, float fi, float fh, inout vec3 alb, inout vec3 emit) {
	if (cu_on < 0.5) { return; }
	vec3 acc = cu_accent(seed);
	float use_acc = step(0.35, cu_h1(seed * 11.3));
	// 设备层：整层百叶，点缀色或深灰
	if (cu_mech(style0, H, fi, seed) > 0.5) {
		alb = vec3(0.66, 0.72, 0.80) * cu_tex(5, u, v);      // 浅蓝灰百叶（第一版用点缀色，红蓝色带像贴的彩条；深灰的又像一道黑带）
		emit *= 0.0;
	}
	// 女儿墙：屋顶下 1.1 米一圈实墙（墙面贴图），最上面 0.14 米压顶亮一档，女儿墙下沿一道暗缝
	float top = H - 1.0;
	float pv = top - v;
	if (pv < 1.1 && pv > -0.05 && H > 9.0) {
		// 玻璃 / 格栅楼：浅色金属压顶；实墙楼：墙面贴图，一部分用点缀色
		vec3 pc = (style0 == 0 || style0 == 4) ? vec3(0.84, 0.87, 0.90) * cu_tex(3, u, v) : mix(col0, acc, use_acc * 0.55) * cu_tex(cu_layer(1, seed), u, v);
		alb = pc * (pv < 0.14 ? 1.0 : 0.94);
		emit = vec3(0.0);
	} else if (pv < 1.3 && pv > 0.0 && H > 9.0) {
		alb *= 0.86;
	}
	// 墙脚一圈暗（街面反上来的光少）：离地 1.5 米内
	alb *= mix(vec3(0.90, 0.92, 0.95), vec3(1.0), smoothstep(-1.0, 1.5, v));
	// 每个朝向的面深浅差一点（两栋挨着的楼、一栋楼的四个面不是一个颜色）
	float face = cu_h1(floor(n.x * 2.0 + 0.5) * 3.0 + floor(n.z * 2.0 + 0.5) * 7.0 + seed * 17.0);
	alb *= mix(0.95, 1.04, face);
}

// ---- 3. 屋顶：屋面卷材贴图 + 一部分楼的屋顶是点缀色防水层 ----
vec3 cu_roof(vec3 rc, float seed, vec2 xz) {
	if (cu_on < 0.5) { return rc; }
	vec3 c = mix(rc, cu_accent(seed) * 0.55 + 0.45, step(0.78, cu_h1(seed * 19.7)) * 0.45);
	if(hb_stock){return c;}
	return c * texture(cu_t, vec3(xz / 8.0, 7.0)).rgb * 1.06;
}
