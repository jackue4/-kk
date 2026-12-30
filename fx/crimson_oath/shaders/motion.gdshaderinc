uniform int kind;
uniform float elapsed;
uniform vec2 timing;
uniform vec4 motion;
uniform vec2 size_m;
uniform float intensity = 1.;
float age(vec4 seed){
	return (elapsed-timing.x*seed.w)/(timing.y*(.61+.39*seed.z));
}
vec3 path(vec4 seed, float u){
	float phi=seed.x*6.283185;
	float radius=mix(.12,1.,sqrt(seed.y))*motion.x;
	float h=motion.y*(.23+.77*fract(seed.y*128.21));
	float r=radius*(1.-exp(-u*3.1));
	float y=(h-motion.z*u)*u;
	if(kind==1){ // converging motes
		phi+=2.7*u;
		r=radius*(1.-u*u);
		y=h*(1.-u)*sin(seed.z*13.)+1.1*u;
	} else if(kind==2){ // rising arcs
		phi+=u*.52;
		r=radius*(.61+.39*u);
		y=h*u+.25*sin(u*6.28);
	} else if(kind==3){ // levitating debris
		r=radius*(.29+.71*(1.-exp(-u*3.5)));
		y=h*(1.-exp(-u*3.7))-motion.z*u*u*u;
	} else if(kind==4){ // moving rupture
		phi=seed.x>.5 ? 0. : 3.141593;
		r*=.82;
	} else if(kind==5){ // fountains
		phi+=.75*u;
		r=radius*(.3+.7*(1.-exp(-u*3.)));
		y=h*sin(u*2.3);
	}
	return vec3(cos(phi)*r,y,-seed.w*motion.w+sin(phi)*r);
}
