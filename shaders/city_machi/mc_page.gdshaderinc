// 旧城成衣铺、樱丘与住宅街共用。每张图切成四份，每份在相邻页取 16 px 外扩。
uniform sampler2DArray hb_machi : filter_linear_mipmap_anisotropic, repeat_disable;
vec3 hb_machi_page(vec2 uv, float page, vec2 dx, vec2 dy) {
	vec2 a = clamp(2.*uv,vec2(0.),vec2(1.99999));
	float id = page + dot(floor(a),vec2(1.,2.));
	vec2 p = (16.+864.*fract(a))/896.;
	return textureGrad(hb_machi,vec3(p,id),dx*(1728./896.),dy*(1728./896.)).rgb;
}
