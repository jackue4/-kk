// 站前、樱丘和高架的沥青用同一米制投影，白线与红色边道留在各自原来的图层。
// SCN-12：颜色直接用材质书第 0 层，不染色、不叠颗粒和凹凸，晴天不反光
vec3 hb_asphalt(inout HbFace h) {
	h.grit=.92;
	return hb_swatch(h,0,3.13).rgb;
}
// 用全城的遮蔽和底层商店的暖冷两种光。高架本身不吃地面的阴影。
vec3 hb_curb_light(vec3 p, float nightness, inout vec3 c) {
	vec4 s=hb_at(p.xz);
	float low=1.-smoothstep(1.7,8.2,p.y+12.-s.r*255.);
	c*=1.-vec3(.15,.12,.07)*s.g*low;
	vec3 storefront_spill=vec3(1.,.553,.245)*s.b+vec3(.434,.73,1.)*s.a;
	return storefront_spill*(.005+.12*smoothstep(.45,.95,nightness))*low;      // 路面调亮以后灯光份额压回来
}
