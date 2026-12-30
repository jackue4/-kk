shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
uniform int kind;
varying vec3 tint;
varying float fade;
varying float droplet;
void vertex() {
	vec4 s = INSTANCE_CUSTOM;
	float side = s.x>0.5 ? 1.0 : -1.0;
	float t = path.x;
	float a = s.x*TAU;
	float u = 0.0;
	float length_m = 0.0;
	float w = 0.011+0.023*s.w;
	vec3 p = vec3(0.0);
	vec3 vel = vec3(0.0);
	if (kind==0) {
		// Hollow ink droplets sucked into the contracting core.
		u = fract(look.w*(1.0+s.z)+s.x);
		float dist = (0.19+pow(1.0-u,1.5)*(2.1+s.w*3.78))*(1.0-0.91*smoothstep(0.71,1.0,look.w));
		a += 1.1*u+2.4*look.w;
		p = vec3(cos(a),sin(a),s.y*1.7-0.85)*dist;
		w = 0.014+0.083*sq(s.w);
		length_m = w;
	} else if (kind==1) {
		float life = 0.28+0.58*s.z;
		float change = fract(t/life+s.y);
		u = change;
		float birth = t-u*life;
		float dist = 1.04+s.w*1.84;
		vec2 d = vec2(cos(a),sin(a));
		float boost = smoothstep(0.52,1.0,t/path.y);
		float drift = s.z*12.0+1.63;
		float z = run(birth/path.y)*path.w;
		vec2 dir = d*(2.5+5.5*s.w);
		p = vec3(d*dist+dir*u*life,drift*u*life+path.z-z+0.27);
		vel = vec3(dir,drift+7.5+33.0*boost);
		length_m = (0.073+0.51*sq(s.y))*(1.0+5.2*boost);
		if (birth<0.0 || birth>path.y) { w = 0.0; }
	} else {
		float dt = kind==2 ? t : (t-path.y);
		float age = max(0.0,dt-s.z*(kind==3 ? 0.083 : 0.14));
		float life = 0.33+s.w*0.91;
		u = sat(age/life);
		float spd = 8.0+s.z*15.9;
		float dz = 2.0*s.y-1.0;
		vel = vec3(cos(a),sin(a),dz*1.39)*spd;
		vel.x *= 0.67;
		if (kind==3) { vel.z -= (0.64+0.43*s.x)*spd; }
		p = vel*0.62*(1.0-exp(-2.5*age));
		p.y -= 4.8*age*age;
		vel.y -= 9.6*age;
		length_m = (0.109+0.61*s.x*s.x)*exp(-2.49*age)*(kind==3 ? 1.94 : 1.0);
	}
	float k = length(MODELVIEW_MATRIX[0].xyz);
	vec3 center = (MODELVIEW_MATRIX*vec4(p,1.0)).xyz;
	vec3 line = mat3(MODELVIEW_MATRIX)*vel;
	vec2 forward = normalize(line.xy*max(0.1,-center.z)+line.z*center.xy+vec2(0.0001,0.0));
	vec2 right = vec2(-forward.y,forward.x);
	vec2 span = (2.0*UV-1.0)*vec2(w,length_m)*smoothstep(0.0,0.09,u)*(1.0-smoothstep(0.64,1.0,u));
	if (w<=0.0) { span = vec2(0.0); }
	VERTEX = center+vec3((span.x*right+span.y*forward)*k,0.0);
	MODELVIEW_MATRIX = mat4(1.0);
	tint = mix(pigment*2.75,PEACH*3.6,sq(s.w));
	if (s.x<0.064) { tint = SILVER*3.0; }
	if (s.y<0.21) { tint = INK; }
	droplet = float(kind==0);
	fade = look.x*(1.0-u*u);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = length(p);
	vec3 c = tint;
	float opacity = 1.0-smoothstep(0.25,1.0,d);
	if (droplet>0.5) {
		opacity = 1.0-smoothstep(0.82,1.0,d);
		c = INK+pigment*(band(d-0.76,0.125)*2.8+0.15*d);
	}
	ALBEDO = c*look.y;
	ALPHA = sat(opacity*fade);
}
