// Polar shells share geometry between the distortion and the broken brush strokes.
// mode 0 is attached to the cutting edge. Mode 1 expands behind each point of passage.
// mode 2 is used twice, for release and for the last short pressure pulse.
uniform int mode;
uniform float pulse_age;
varying vec2 polar;
varying vec2 radial;
varying float mask;
varying float number;
varying float age;
varying float face;
void vertex() {
	float id = UV2.x;
	float theta = UV.x*TAU;
	float across = UV.y;
	float t = path.x;
	float seed = id*3.53+look.z;
	float a = t*2.35+seed;
	vec2 unit = vec2(cos(theta),sin(theta));
	float undulate = sin(5.0*theta+a)+sin(8.0*theta-a*1.27)*0.46+sin(17.0*theta+3.0*a)*0.24;
	float r = 0.0;
	float z = 0.0;
	float elapsed = 0.0;
	float fade = 1.0;
	float along = 0.0;
	if (mode == 0) {
		float y = across*1.23;
		r = (4.04+0.16*undulate)*y;
		z = -0.78+3.83*pow(y,2.65)+0.17*undulate*y;
		r *= 0.14+0.86*smoothstep(-0.044,0.115,t);
		elapsed = t;
	} else if (mode == 1) {
		// Leave the crests at evenly spaced points regardless of acceleration.
		float fraction = (id+0.19)*0.1;
		float birth = at_range(fraction);
		elapsed = t-birth;
		float u = sat(elapsed/0.98);
		float loss = wake_decay(elapsed+0.094,fraction);
		float breaks = 0.19+0.15*sin(theta*3.0+seed)+0.04*cos(theta*9.0-seed);
		fade = smoothstep(0.0,0.074,elapsed)*(1.0-smoothstep(breaks,breaks+0.62,loss));
		float radius = 2.26+4.18*(1.0-sq(1.0-u))+0.16*sin(a);
		r = radius*(0.69+across*0.41)+0.21*undulate;
		along = fraction*path.w;
		z = -along+0.38+1.61*(across-0.5)+0.17*undulate;
		z += (0.55+u*1.93)*sin(theta+seed*0.54)+0.3*u;
	} else {
		elapsed = pulse_age-0.094*id;
		float u = sat(elapsed/(0.83+0.08*id));
		fade = smoothstep(0.0,0.047,elapsed)*(1.0-smoothstep(0.21,1.0,u));
		r = (0.32+7.35*(1.0-pow(1.0-u,2.2)))*(0.49+0.61*across+0.048*undulate);
		z = (across-0.9)*r*0.65+id*0.42+0.3*undulate;
		z += sin(theta+id*1.7)*r*0.24*id;
	}
	vec3 p = vec3(unit*r,z);
	// Empty rings cost no fragment work, even when looking directly into the wave.
	VERTEX = fade>0.0001 ? p : vec3(0.0);
	vec3 v = (MODELVIEW_MATRIX*vec4(p,1.0)).xyz;
	vec3 w = mat3(MODELVIEW_MATRIX)*vec3(unit,0.0);
	radial = normalize(w.xy*max(0.01,-v.z)+v.xy*w.z+vec2(0.00001));
	face = abs(normalize(MODELVIEW_MATRIX[2].xyz).z);
	polar = vec2(theta,across);
	number = id;
	mask = fade;
	age = elapsed;
}
