shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;
#include "common.gdshaderinc"
#include "fault.gdshaderinc"
uniform int kind;
varying vec3 light_vec;
varying float heat;
varying vec3 sky;
varying vec3 stone_pos;

void vertex() {
	vec4 s = INSTANCE_CUSTOM;
	float side = s.w<0.5 ? -1.0 : 1.0;
	float z = s.x*path.w;
	float ground_time = ground_age(z);
	float age = ground_time-s.z*0.086;
	vec3 origin = vec3(fault(z)+side*(0.12+s.y*0.38),0.0,-z);
	float size = 0.078+0.66*sq(s.z);
	vec3 v = VERTEX;
	float visible = floor_remains(ground_time,z);
	vec3 p = origin;
	float a = max(0.0,age);
	float rot = a*(4.8+6.0*s.w);
	float rot_b = rot;
	if (kind == 0) {
		// Wedges on both sides are pushed upwards, then settle at an angle.
		p.x += side*(0.21+0.61*s.y);
		float heave = smoothstep(0.0,0.164,a)*(1.0-0.78*smoothstep(0.174,0.54+s.y*0.21,a));
		float raise = smoothstep(0.0,0.12,a);
		p.y += size*(heave*1.25+raise*0.19-0.18);
		p.x += side*heave*0.33;
		rot = -side*(0.62+heave)*s.y;
		rot_b = 0.25*heave;
		v *= vec3(1.55,0.71,1.29);
	} else {
		if (kind==2) {
			z = path.w+(s.x-0.5)*2.0;
			p = vec3(side*s.z*0.4,0.01,-z);
			visible = floor_remains(path.x-path.y,path.w);
			age = path.x-path.y-s.x*0.073;
			a = max(0.0,age);
			size *= 1.28;
		}
		float g = 21.0;
		float vy = 3.61+8.32*s.y;
		float bounce = 2.0*vy/g;
		float second = clamp(a-bounce,0.0,0.38*bounce);
		float first = min(a,bounce);
		p.y += size*0.34+first*(vy-0.5*g*first)+second*(vy*0.38-0.5*g*second);
		float motion = first+0.48*second;
		p.x += side*(1.45+3.5*abs(s.w-0.5)+s.y*1.86)*motion;
		p.z += (kind==2 ? s.x*11.3-8.65 : (s.z-0.77)*6.18)*motion;
		rot = motion*(4.1+12.0*s.x);
		rot_b = motion*(8.9*s.w+6.76*s.z);
		size *= (0.32+0.71*s.y)*(1.0-smoothstep(1.21,2.15,a));
		v *= vec3(0.49+s.z*0.64,0.34+s.w*0.77,0.91);
	}
	float radius = size*visible*smoothstep(0.0,0.053,a);
	v.x += (s.w-0.53)*v.y*v.z;
	v.z += (s.y-0.5)*v.x;
	v.xz = turn(s.x*8.4)*v.xz;
	v.xy = turn(rot)*v.xy;
	v.yz = turn(rot_b)*v.yz;
	VERTEX = p+v*radius;
	stone_pos = v*3.2+s.zzz*21.3;
	light_vec = mat3(MODELVIEW_MATRIX)*(vec3(0.0,0.73,-z)-p);
	sky = mat3(MODELVIEW_MATRIX)*vec3(0.26,0.89,0.41);
	heat = look.y*(0.35+0.86*s.z)*exp(-a*2.72);
}
void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	n *= sign(dot(n,VIEW));
	float lit = sat(dot(n,normalize(light_vec)));
	float above = sat(dot(n,normalize(sky)));
	float rim = pow(1.0-abs(dot(n,VIEW)),4.0);
	float f = noise2(stone_pos.xz*3.7+stone_pos.y);
	vec3 rock = vec3(0.055,0.062,0.077)*(0.24+above*1.75)*(0.5+f);
	rock += pigment*heat*(0.03+1.47*sq(lit)+rim*0.41);
	rock += PEACH*heat*sat(2.6*lit-1.9)*rim;
	ALBEDO = rock;
}
