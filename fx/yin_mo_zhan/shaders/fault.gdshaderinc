// Meter-scale irregularity shared by the fissure, lifted lip and airborne debris.
float fault(float z) {
	float a = noise2(vec2(z*1.1,look.z+31.0))-0.5;
	float b = noise2(vec2(z*4.65,look.z+10.3))-0.5;
	float c = noise2(vec2(z*11.36,look.z+6.7))-0.5;
	return a*0.42+b*0.21+c*0.068;
}
float ground_birth(float dist) {
	// The rear chord of the blade reaches the floor after its tip.
	return at_range((dist+min(1.58,path.w*0.11))/path.w);
}
float ground_age(float dist) {
	return path.x-ground_birth(dist);
}
float floor_remains(float age, float dist) {
	float position = sat(dist/path.w);
	return 1.0-smoothstep(1.56+0.31*position,1.98+0.35*position,age);
}
