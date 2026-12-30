// 层号与 district_kit.py 一起校验。前段 CE 与海岸共用，后段樱丘与高架共用。
const int HB_SLOTS[48]=int[48](
	19,16,0,52,6,10,34,36,31,24,30,46,48,48,48,38,54,48,51,32,
	0,0,17,19,3,3,15,14,5,35,34,46,9,36,38,4,24,26,52,32,34,35,7,38,16,21,38,53
);
void hb_fit(inout HbFace h, int layer, vec3 normal, vec3 px, vec3 py, vec2 at, vec2 ux, vec2 uy) {
#ifndef HB_LITE
	if(hb_stock && layer>=0 && layer<48 && h.distance_m<85.) {
		int slot=HB_SLOTS[clamp(layer,0,47)];
		vec4 pbr=textureGrad(hb_book,vec3(at,float(slot+64)),ux,uy);
		vec3 a=cross(py,normal),b=cross(normal,px);
		vec3 u=a*ux.x+b*uy.x,v=a*ux.y+b*uy.y;
		vec2 slope=(pbr.rg*2.-1.);
		float k=1.-smoothstep(30.,85.,h.distance_m);
		float q=inversesqrt(max(max(dot(u,u),dot(v,v)),1.e-13));
		h.bump=(u*slope.x+v*slope.y)*(q*k);
		h.grit=mix(h.grit,pbr.b,k);
		h.alloy=pbr.a*k;
	}
#endif
}
