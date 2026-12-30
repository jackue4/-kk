shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
#include "common.gdshaderinc"
#include "fault.gdshaderinc"
varying vec2 plane;
void vertex() {
	plane = vec2((UV.x-0.5)*12.0, UV.y*(path.w+10.0)-5.0);
	VERTEX = vec3(plane.x,0.023,-plane.y);
}
void fragment() {
	float x = plane.x;
	float z = plane.y;
	float t = ground_age(z);
	float dt = path.x-path.y;
	float tail = floor_remains(t,z);
	float front = path.z-z;
	float end = length(vec2(x,z-path.w));
	float omega = smoothstep(-0.02,0.043,dt)*(1.0-smoothstep(0.11,1.4,dt));
	float initial = length(plane);
	float charge = smoothstep(0.0,0.31,look.w)*(1.0-smoothstep(0.0,0.51,path.x));
	float track = smoothstep(-0.08,0.08,t)*smoothstep(-0.95,0.061,z)*(1.0-smoothstep(0.0,1.31,z-path.w));
	float edge = fault(z);
	float side = x-edge;
	float dist = abs(side);
	float grit = fbm(plane*vec2(4.1,2.4));
	float stone = fbm(plane*1.57+grit*1.76);
	float ridge = dist-0.34*(stone+0.56*grit)*smoothstep(-0.08,0.21,t);
	float center = 1.0-smoothstep(0.08,0.22,ridge);
	float deep = 1.0-smoothstep(0.0,0.09,dist-0.086*(stone+grit));
	float fire = exp(-max(0.0,t)*1.83);
	float molten = (bell(ridge+0.054,0.054)*1.8+0.5*deep)*fire;
	// Secondary fracture lines branch out from the offset central fault.
	float l = side>0.0 ? 0.0 : 7.0;
	float cell = (z+dist*0.67+0.39*stone+0.1*grit)*0.50+l*0.51;
	float split = abs(fract(cell)-0.5);
	float length_m = 2.12+hash1(floor(cell)*1.8+l+look.z)*2.55;
	float thin = sat(1.0-dist/length_m);
	float vein = band(split,0.02*thin+0.032*thin*thin)*thin;
	vein = min(1.0,vein*1.95);
	vein *= smoothstep(0.05,0.16,t-0.046*dist);
	float spark = band(ridge,0.018)*(0.45+grit);
	float stain = exp(-dist*0.91)*smoothstep(0.12,0.71,stone*0.78+grit*0.43);
	float ripple = bell(dist-0.95-t*4.1,0.22+stone*0.29)*exp(-max(0.0,t)*4.0);
	float burst = bell(end-omega*2.18,0.68)*omega;
	float shadow = 0.52*bell(initial,2.72)*charge+0.72*bell(front-1.0,2.36)*bell(x,2.16)
				 *smoothstep(-0.02,0.17,path.x)*(1.0-smoothstep(0.0,0.86,dt));
	float debris = sat(stain*1.24+center+vein+ripple*0.52)*track;
	float ring = initial+0.28*(grit-0.5)+0.31*(stone-0.5);
	float seal = (bell(ring-1.87,0.08)+bell(ring-2.3,0.032)+bell(ring-1.91,0.23)*0.55)*charge;
	float a = sat(debris+shadow+seal+0.64*burst+bell(end,2.1)*omega);
	float hot = (molten+spark*fire*1.9+0.88*vein*fire+0.34*ripple)*track;
	vec3 c = mix(vec3(0.065,0.058,0.059)*(0.44+stone),INK,sat((center+vein)*track));
	c += pigment*(hot+0.21*shadow+seal*1.2+burst+omega*deep*bell(end,2.0))*look.y;
	c += PEACH*(0.41*hot*spark+0.16*seal)*look.y;
	ALBEDO = c;
	ALPHA = sat(a*tail*look.x)*(1.0-smoothstep(5.16,6.0,abs(x)));
}
