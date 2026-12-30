// SCN-05  一层固有色和明度偏差，一层局部法线、粗糙度与金属比例。
// 颜色已经按颜料校正。保持屏幕色直到各区原来的 sRGB 转换，不让引擎把法线也转进线性空间。
#ifdef HB_LITE
// PF-182 弱显卡档：各向异性一次取样要读好几倍的纹素，斜看的地面和墙只用普通三线性。
uniform sampler2DArray hb_book : filter_linear_mipmap, repeat_enable;
#else
uniform sampler2DArray hb_book : filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform bool hb_stock = false;

struct HbFace {
	vec2 at;
	vec2 dx;
	vec2 dy;
	vec3 u;
	vec3 v;
	vec3 bump;
	float distance_m;
	float grit;
	float alloy;
};

// 建筑幕墙、倾斜屋面和街道按米投影，沿用真实楼高。三角切换、楼被打穿后仍然连续。
// 先对场景坐标求导，不能在材质索引、路面边缘或窗格的分支中对折返 UV 求导。
HbFace hb_face(vec3 p, vec3 eye_n, mat3 inv_rotate, float distance_m) {
	HbFace h;
	vec3 n=inv_rotate*eye_n;
	vec3 u=vec3(1.,0.,0.);
	vec3 v=vec3(0.,0.,1.);
	if(abs(n.y)<.64) {
		u=normalize(vec3(n.z,0.,-n.x)+vec3(1e-6,0.,0.));
		v=vec3(0.,-1.,0.);
	}
	vec3 x=dFdx(p);
	vec3 y=dFdy(p);
	h.at=vec2(dot(p,u),dot(p,v));
	h.dx=vec2(dot(x,u),dot(x,v));
	h.dy=vec2(dot(y,u),dot(y,v));
	h.u=u*inv_rotate;
	h.v=v*inv_rotate;
	h.bump=vec3(0.);
	h.distance_m=distance_m;
	h.grit=.83;
	h.alloy=0.;
	return h;
}
vec4 hb_swatch(HbFace h, int i, float period) {
	float k=1./period;
#ifdef HB_FLOW
	return texture(hb_book,vec3(h.at*k,float(i)));      // 手机上 textureGrad 慢一截，坐标连续的面不用它
#endif
	return textureGrad(hb_book,vec3(h.at*k,float(i)),h.dx*k,h.dy*k);
}
void hb_dress(inout HbFace h, inout vec3 pigment, int i, float metres, float colour, float cover) {
	if(hb_stock && cover>.003) {
		vec4 dye=hb_swatch(h,i,metres);
		float grain=clamp(2.*dye.a,.52,1.61);
		vec3 material=mix(pigment*grain,dye.rgb,colour);
		pigment=mix(pigment,material,cover);
#ifndef HB_LITE
		if(h.distance_m<93.) {
			vec4 pbr=hb_swatch(h,i+64,metres);
			float near_k=(1.-smoothstep(37.,93.,h.distance_m))*cover;
			vec2 d=clamp(2.*pbr.rg-1.,vec2(-.47),vec2(.47));
			h.bump=mix(h.bump,(h.u*d.x+h.v*d.y)*.94,near_k);
			h.grit=mix(h.grit,pbr.b,near_k);
			h.alloy=mix(h.alloy,pbr.a,near_k);
		}
#endif
	}
}
// 依物体的漆色保留街区配色。不把窗花、标题、发光像素用整片贴图遮掉。
int hb_enamel(vec3 c) {
	return (c.r>c.b*1.32 && c.r>c.g*1.37) ? 44 : (c.g>c.r*1.18 && c.g>c.b*.88 ? 43 : 54);
}
int hb_facing(int k) {
	if(k<4) { return k==0 ? 4 : (k==1 ? 12 : (k==2 ? 9 : 14)); }
	if(k<8) { return k==4 ? 5 : (k==5 ? 6 : (k==6 ? 52 : 10)); }
	if(k<12) { return k==8 ? 50 : (k==9 ? 7 : (k==10 ? 46 : 49)); }
	return k==12 ? 11 : (k==13 ? 8 : (k==14 ? 61 : 23));
}
float hb_course(int slot) {
	if(slot==5 || slot==6 || slot==49) {return 2.14;}
	if(slot==7 || slot==9 || slot==8 || slot==52) {return 2.40;}
	if(slot==14 || slot==23) {return 2.86;}
	if(slot==12 || slot==4 || slot==10) {return 4.0;}
	return 3.2;
}
vec3 hb_polish(vec3 n, HbFace h) {
#ifdef HB_LITE
	return normalize(n);
#endif
	return normalize(n+h.bump-n*dot(n,h.bump));
}
