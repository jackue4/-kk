// 与 scripts/city_harbor/grove.gd 一起使用。UV2.y 为零的原树、草和近景件保持原有变换。
// 显示区间以主相机为准，光源渲染阴影时不允许按光源距离选树。
uniform vec4 hb_branch[48];
uniform vec4 hb_limit[48];

vec4 hb_branch_data(float tag, vec3 initial, vec3 eye) {
	if(tag > -1024.5){return vec4(initial,1.);}
	int key=clamp(int(-tag-1025.+.5),0,47);
	vec4 center=hb_limit[key];
	vec4 root=hb_branch[key];
	float r2=dot(center.xyz-eye,center.xyz-eye);
	float active_tree=step(root.w*root.w,r2);
	if(center.w>0. && r2>=center.w*center.w){active_tree=0.;}
	return vec4(root.xyz,active_tree);
}
