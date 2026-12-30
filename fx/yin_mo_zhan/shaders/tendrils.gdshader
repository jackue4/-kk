shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
#include "common.gdshaderinc"
uniform int kind;
varying vec4 line;
varying float life;
void vertex() {
	float id = UV2.x;
	float key = id+look.z;
	float n = hash1(key+2.36);
	float m = hash1(key+6.47);
	float l = hash1(key-1.37);
	float u = UV.x;
	float across = UV.y*2.0-1.0;
	float t = path.x;
	float charge = look.w;
	float fang = step(0.63,m);
	float fine = 1.0-step(0.46,l);
	float angle = n*TAU;
	float a = angle;
	float width = 0.016+0.026*l+0.041*fang;
	float radius = 0.0;
	float z = 0.0;
	float depth = 0.0;
	life = 1.0;
	if (kind==0) {
		float draw = 0.51+0.55*sin(PI*charge);
		draw -= 0.44*smoothstep(0.73,0.98,charge);
		float rush = smoothstep(-0.02,0.12,t);
		float k = u*(1.9+n*4.0);
		radius = (0.32+k+0.18*sin(3.3*k+t*12.0+angle))*draw+1.15*rush;
		z = draw*((m-0.5)*k+0.37*sin(angle+u*5.0))+rush*(1.12-2.0*l);
		depth = (l-0.5)*2.58;
		a += 4.0*charge-k*(0.55+0.43*l)+rush*1.19+0.19*sin(7.0*u+t*14.0);
		width *= 1.38+1.5*fang;
		life = smoothstep(0.02,n*0.54+0.24,charge)*(1.0-smoothstep(-0.045,0.069,t));
	} else {
		float turn_speed = 0.33+1.14*m;
		float wind = t-u*0.54;
		float cycle = fract(t*turn_speed+id*0.487);
		float offset = cycle*8.1*fine;
		z = 0.61+offset+u*(4.2+13.8*n);
		float cone = 0.7+0.57*sin(wind*3.46+angle);
		radius = 0.36+0.57*l+z*(0.035+0.095*m)+cone;
		a += 1.77*wind+0.62*sin(2.35*wind+angle)-u*(0.52+0.87*l);
		a += 0.051*sin(9.6*u-6.4*t+angle);
		float age = t-at_range((path.z-z)/path.w);
		life = (1.0-smoothstep(path.z+0.3,path.z+2.8,z))*(1.0-smoothstep(0.147,0.461,age));
		if (fine>0.5) { life *= sin(cycle*PI); }
		width *= 0.91+0.23*fang;
	}
	vec2 radial = vec2(cos(a),sin(a));
	vec2 tangent = vec2(-radial.y,radial.x);
	vec3 p = vec3(radial*radius,z);
	float noise = noise2(vec2(31.1*u+key*5.3,t*8.6));
	p.xy += (0.023+fine*0.083)*(noise-0.5)*tangent;
	vec3 dir = vec3(tangent,0.57*sin(a));
	p.xz = turn(depth)*p.xz;
	dir.xz = turn(depth)*dir.xz;
	p += dir*across*width*pow(max(0.0,sin(u*PI)),0.51)*(0.55+noise);
	VERTEX = p;
	line = vec4(u,across,m,l);
}
void fragment() {
	float u = line.x;
	float edge = 1.0-abs(line.y);
	float ink = step(0.63,line.z);
	float speed = path.x*6.7;
	float n = fbm(vec2(u*9.0-speed,line.z*4.2+line.y));
	float hot = smoothstep(0.13,0.63,n);
	float flare = band(line.y,0.13)*hot;
	vec3 c = pigment*(1.52+hot*0.75)+PEACH*flare*2.64;
	if (line.z < 0.096) { c = mix(SILVER*1.68,PEACH*1.9,hot); }
	if (ink>0.5) { c = mix(INK,pigment*0.69,sq(1.0-edge)*smoothstep(0.37,0.77,n)); }
	ALBEDO = c*look.y;
	ALPHA = sat((ink*0.57+hot)*life*look.x*smoothstep(0.0,0.31,edge)*sin(PI*u));
}
