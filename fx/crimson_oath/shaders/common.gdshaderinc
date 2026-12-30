const vec3 RUBY = vec3(1.,0.001,0.028);
const vec3 ROSE = vec3(1.,0.003,0.18);
const vec3 ULTRA = vec3(0.114,0.009,1.);
const vec3 PEARL = vec3(1.,0.54,0.91);
float sat(float x){ return clamp(x,0.,1.); }
float sq(float x){ return x*x; }
float hash21(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float n2(vec2 p){
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.,0.)),f.x),
		mix(hash21(i+vec2(0.,1.)),hash21(i+vec2(1.)),f.x),f.y);
}
float fb(vec2 p){
	mat2 r=mat2(vec2(1.68,1.21),vec2(-1.21,1.68));
	float h=n2(p)*.54;
	p=r*p+18.3; h+=n2(p)*.27;
	p=r*p+4.9; h+=n2(p)*.13;
	return h+n2(r*p)*.06;
}
float line(float x, float w) {
	float aa=max(fwidth(x)*.65,.0001);
	return 1.-smoothstep(max(0.,w-aa),w+aa,abs(x));
}
float shape(float x,float w){return 1.-smoothstep(0.,w,abs(x));}
mat2 spin(float a){ return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a))); }
