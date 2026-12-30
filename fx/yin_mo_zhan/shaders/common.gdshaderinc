// x seconds since release, y flight duration, z current range, w end range.
// Distances are in the blade's scaled local frame. +Z is the trailing direction.
uniform vec4 path;
uniform float burst_weight = 0.67;
uniform vec4 look; // envelope, energy, seed phase, fraction of charging complete
uniform vec3 pigment : source_color = vec3(1.0, 0.042, 0.085);
const vec3 INK = vec3(0.002, 0.00045, 0.0015);
const vec3 PEACH = vec3(1.0, 0.39, 0.28);
const vec3 SILVER = vec3(0.65, 0.77, 0.84);
float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float bell(float x, float w) { return exp2(-sq(x / max(w, 0.0001))); }
float band(float x, float w) {
	float aa = max(0.00001, fwidth(x) * 0.6);
	return (1.0 - smoothstep(max(0.0, w-aa), w+aa, abs(x))) * min(1.0, 1.7*w/aa);
}
float hash1(float f) { return fract(sin(f * 31.213 + 6.51) * 18475.221); }
float hash2(vec2 p) {
	vec3 x = fract(vec3(p.xyx)*vec3(0.1031,0.1030,0.0973));
	x += dot(x, x.yzx+33.33);
	return fract((x.x+x.y)*x.z);
}
float noise2(vec2 p) {
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 i = floor(p);
	return mix(mix(hash2(i),hash2(i+vec2(1.0,0.0)),f.x),
	           mix(hash2(i+vec2(0.0,1.0)),hash2(i+1.0),f.x),f.y);
}
mat2 turn(float a) {return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));}
float fbm(vec2 p) {
	mat2 m = mat2(vec2(1.76,1.01),vec2(-1.01,1.76));
	float f = noise2(p)*0.535;
	p = m*p+9.3; f += noise2(p)*0.267;
	p = m*p-27.7; f += noise2(p)*0.133;
	return f+noise2(m*p)*0.065;
}
float fold(vec2 p) {
	vec2 q = p+vec2(fbm(p+9.3),fbm(p-15.25))*1.62;
	return fbm(q);
}
float run(float u) {
	float v = sat(u);
	return v*(0.07+v*(0.93-burst_weight+burst_weight*v*v*v));
}
float slope_at(float u) {
	return 0.07+2.0*(0.93-burst_weight)*u+5.0*burst_weight*u*u*u*u;
}
// Inverse of run() for the local age of debris at any point on the cut.
float at_range(float distance_ratio) {
	float p = sat(distance_ratio);
	float u = pow(p,0.2);
	for (int i = 0; i < 6; i++) {
		u -= (run(u)-p)/slope_at(u);
	}
	return u*path.y;
}
// Local life of the pressure wake. The faster, denser part near the impact
// persists a little longer, making birth order readable even on a fast cast.
float wake_decay(float seconds_alive, float fraction) {
	return sat((seconds_alive-0.39-0.82*sat(fraction))/0.59);
}
vec3 colorize(float level) {
	vec3 c = mix(INK, pigment*0.12, smoothstep(0.0,0.49,level));
	c += pigment*sq(max(level-0.32,0.0))*2.4;
	c += PEACH*sq(max(level-0.76,0.0))*5.0;
	return c;
}
