shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
varying vec3 strip;
varying float opacity;
void vertex() {
	float u = UV.x;
	float across = UV.y*2.0-1.0;
	float id = UV2.x;
	float key = id+look.z;
	float a = hash1(key+7.0);
	float b = hash1(key+2.8);
	float c = hash1(key-3.9);
	float primary = 1.0-step(3.5,id);
	float sign_y = mod(id,2.0)<1.0 ? -1.0 : 1.0;
	float phase = 6.28*b;
	float thrust = smoothstep(0.34,1.0,path.x/path.y);
	float z = u*(7.7+9.0*a+5.0*primary)*(0.86+thrust*0.63);
	float t = path.x-z*0.051;
	float angle = phase+sin(t*4.4+phase)*0.63+z*(0.07+0.08*b);
	float fan = (0.3+u*1.9)*(0.52+c*0.85);
	float x = cos(angle)*fan;
	float y = sin(angle)*fan + sign_y*(0.45+primary*0.2+c*0.55);
	if (id < 1.5) {
		y = (1.23+0.58*sin(t*3.5+z*0.11)+u*1.6)*sign_y;
		x = (sin(t*4.0+id*2.0)*0.67+0.5)*sign_y;
	}
	if (id > 10.5) {
		y = sign_y*(3.35+sin(t*5.0+phase)*0.38-u*0.37);
		x *= 0.52;
	}
	float width = (0.39 + 0.56*b+primary*1.04)*(0.74+0.8*u)*(1.0-0.67*u);
	float tilt = sin(angle*1.37+phase)*0.97;
	vec2 normal = vec2(sin(tilt),cos(tilt));
	vec2 p = vec2(x,y)+normal*across*width;
	p.y += (0.065*sin(z*1.56-7.0*path.x+phase)+0.025*sin(z*4.3-15.0*path.x))*(0.68+u);
	float behind = z+0.54+0.16*abs(y)*abs(y);
	VERTEX = vec3(p,behind);
	strip = vec3(u,across,id);
	float age = path.x-at_range((path.z-behind)/path.w);
	opacity = (1.0-smoothstep(path.z+1.3,path.z+4.05,behind))
			* (1.0-smoothstep(0.125,0.395,age));
}
void fragment() {
	float u = strip.x;
	float v = strip.y;
	float id = floor(strip.z+0.5);
	float t = path.x;
	float w = 0.91-u*0.34;
	float sign_y = mod(id,2.0)<1.0 ? 1.0 : -1.0;
	vec2 p = vec2(u*6.0-t*5.8,v*2.3+id*4.8);
	float rip = fbm(p*vec2(1.0,0.52));
	float g = fbm(p*vec2(1.3,3.3)+rip*2.1);
	float h = fbm(p*vec2(1.35,9.0)+vec2(g,2.0*rip));
	float d = (v*sign_y+0.23*(rip-0.48)+0.13*(g-0.5)+0.031*(h-0.5))/w;
	float hot = smoothstep(0.29,0.74,0.5*g+0.4*rip+0.21*h);
	float edge = band(d-0.29,0.032)*0.92+band(d-0.43,0.012)*0.49;
	float mask = smoothstep(-1.16,0.13,d)* (1.0-smoothstep(0.28,0.48,d));
	float cloud = smoothstep(0.01,0.51,g*0.72+h*0.31-0.28*u);
	float core = 1.0-step(3.5,id);
	float red = 1.0-step(1.5,abs(id-0.5));
	float veins = bell(d-0.27,0.125)+bell(d-0.13-0.3*(g-0.5),0.028)*0.62;
	vec3 ink = colorize(0.065+g*0.29+hot*0.16);
	vec3 silk = colorize(0.24+hot*0.187+0.17*h+0.24*rip);
	silk += pigment*(0.47*veins+edge*2.4) + PEACH*(veins*0.12+edge*(0.55+2.45*hot));
	float luminous = red+(1.0-red)*core*0.61;
	vec3 c = mix(ink,silk,luminous);
	c += (1.0-core)*pigment*(edge*hot*0.89+0.05*veins);
	ALBEDO = c*look.y;
	float a = max(mask*cloud*(0.82+0.18*core),edge*(0.25+0.75*hot)*max(0.58,core));
	ALPHA = sat(a*opacity*look.x*smoothstep(0.0,0.06,u)*(1.0-smoothstep(0.4,1.0,u)));
}
