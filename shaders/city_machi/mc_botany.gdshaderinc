// 不同树种在数组内保留独立的 mip，不让叶、花、枝干的通道相互污染。
uniform sampler2DArray hb_tree : filter_linear_mipmap, repeat_enable;
varying flat float hb_specimen;
vec4 hb_spray(vec2 uv, bool coast, float strain) {
	vec2 st = uv * vec2(4.,2.);
	vec2 cell = floor(st);
	float idx = cell.x+cell.y*4.;
	if (coast && idx > 6.5) { idx = 8.; }
	else if (strain>.472 && idx<.5) { idx = 9.; }
	else if (strain>.586 && idx>1.5 && idx<2.5) { idx = 10.; }
	else if (coast && idx>.5 && idx<1.5) { idx=9.; }
	else if (coast && idx>2.5 && idx<3.5) { idx=10.; }
#ifdef HB_LITE
	return texture(hb_tree,vec3(st,idx));      // 图集四边相接，不取小数也是同一个像素；Adreno 上 textureGrad 贵一截
#else
	return textureGrad(hb_tree,vec3(fract(st),idx),dFdx(st),dFdy(st));
#endif
}
vec3 hb_trunk(vec3 c, vec3 w, float s) {
	// 树皮肌理在主枝方向上拉长。树皮沟壑和湿根只改变受光，不改变碰撞。
	vec2 p = vec2(w.x*.824+w.z*.562,w.y*.54);
	vec3 a = texture(hb_tree,vec3(p,11.)).rgb;
	float light = 1.038+(a.r-.526)*1.13+(a.b-.5)*.35;
	vec3 wood = mix(vec3(.297,.234,.217),vec3(.481,.351,.279),s);
	return mix(c*.86 + wood*.22, vec3(.49,.525,.391),.35*a.g)*light;
}
