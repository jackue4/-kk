// Shared local-space dynamics. No TIME, global uniforms or camera dependencies.
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform vec4 phase = vec4(0.0,1.0,0.0,-1.0); // time, level, kick, release seconds
uniform vec4 drive = vec4(1.0,1.0,1.0,1.0); // gain, ignition, radial and vertical growth
uniform bool ember = false;
uniform vec3 dusk;
uniform vec3 crest;
uniform vec3 mantle;
uniform vec3 heart;
uniform vec3 rim;
uniform vec3 pearl;

float sat(float v) { return clamp(v, 0., 1.); }
float sq(float v) { return v*v; }
float bell(float v) { return exp2(-v*v); }
float fade(float a, float b, float x) { return 1. - smoothstep(a,b,x); }
float span(float x, float a, float b, float c, float d) { return smoothstep(a,b,x)*fade(c,d,x); }
float rnd(float s) {
	vec3 p = fract(vec3(s)*vec3(.1031,.1030,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
vec2 polar(float a) { return vec2(sin(a),cos(a)); }
vec3 cyl(float a, float r, float h) { return vec3(sin(a)*r, h, cos(a)*r); }
vec2 rot(vec2 p, float a) {
	float c=cos(a), s=sin(a);
	return vec2(c*p.x-s*p.y,s*p.x+c*p.y);
}
vec4 noise4(vec2 p) { return texture(field, p); }
vec2 curl(vec2 p) { return texture(field,p).gb - .5; }
float fbm(vec2 p) { return texture(field,p).r; }
float second() { return sat(phase.y-1.0); }
float third() { return sat(phase.y-2.0); }
float force() { return sat((phase.y-1.0)*.5); }
float launch(float h) { return smoothstep(h*.205,h*.205+.095,phase.x); }
float lift() { return .28+.72*drive.w; }
float radius() { return (.4+.6*drive.z)*(1.+phase.z*.092); }
float aa(float x,float halfwidth) {
	float d=max(fwidth(x)*.56,.0001);
	return fade(halfwidth-d,halfwidth+d,abs(x));
}
vec3 strata(float h) {
	vec3 col=mix(heart,mantle,smoothstep(.18,.65,h));
	col=mix(col,crest,smoothstep(.57,.84,h));
	return mix(col,dusk,smoothstep(.80,1.,h));
}
// Blend RGB energy separately from blockage. This retains coloured edges in daylight.
vec3 light_out(vec3 rgb, float blocked) {
	vec3 k=max(vec3(0.),rgb)*drive.x*drive.y;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		float m=max(.0005,max(max(k.x,max(k.y,k.z)),blocked*drive.y));
		float coverage=min(m,1.);
		return max(vec3(0.),1.055*pow(k/coverage,vec3(.416667))-.055)*pow(coverage,.819);
	#else
		return k;
	#endif
}
float cover(float a) { return sat(a*drive.y*min(1.,drive.x)); }
