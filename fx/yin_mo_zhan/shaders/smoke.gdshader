shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
#include "fault.gdshaderinc"
uniform int kind;
varying vec4 fleck;
varying vec3 state;
void vertex() {
	vec4 s = INSTANCE_CUSTOM;
	float side = s.w>0.5 ? 1.0 : -1.0;
	float z = s.x*path.w;
	// Death time is strictly increasing with emission time. Randomness only
	// controls position, shape and drift. Neither side gets a longer lifetime.
	float birth = ground_birth(z)+0.024+0.09*s.z;
	float momentum = run((birth-0.024)/(path.y+0.09));
	float life = 0.94+0.82*momentum;
	vec3 origin = vec3(fault(z)+0.51*side,0.0,-z);
	float radius = 1.24+1.66*s.y;
	float speed = 1.71+2.34*s.y;
	if (kind==1) {
		// The impact throws a second, later generation of dust into the air.
		birth = path.y+0.115+0.092*s.z;
		life = 1.76+0.123*s.z;
		origin = vec3(cos(s.x*TAU),0.0,sin(s.x*TAU)-path.w);
		radius *= 1.11+0.25*s.w;
	}
	float a = max(0.0,path.x-birth);
	float u = sat(a/life);
	float move = (1.0-exp(-a*2.16))*speed;
	vec3 p = origin;
	if (kind==0) {
		p.x += side*move;
		p.z += a*(s.z-0.56)*3.01;
	} else {
		p.xz += move*vec2(cos(s.x*TAU),sin(s.x*TAU));
		p.z -= 0.64*move*(0.23+s.w);
		p.y += 0.52*move*s.w*s.w;
	}
	p.y += (0.19+s.z*1.34)*move*0.36+0.26*u+0.56*u*u;
	p.x += 0.38*sin(17.0*s.y+3.7*a)*u;
	p.y += 0.29*sin(11.0*s.x+2.8*a)*u;
	float size = smoothstep(0.0,0.16,a)*(0.65+0.76*u)*radius;
	if (u>=1.0) {size = 0.0;}
	vec2 uv = (2.0*UV-1.0)*size;
	uv.y *= 0.88;
	float k = length(MODELVIEW_MATRIX[0].xyz);
	vec3 up = normalize(MODELVIEW_MATRIX[1].xyz);
	VERTEX = (MODELVIEW_MATRIX*vec4(p,1.0)).xyz + vec3(uv*k,0.0);
	MODELVIEW_MATRIX = mat4(1.0);
	state = vec3(u,side,p.y+dot(uv,up.xy));
	fleck = s;
}
void fragment() {
	float u = state.x;
	vec2 q = (UV*2.0-1.0);
	float r = length(q);
	vec2 p = turn(fleck.y*3.14+state.y*(u*1.33+0.28*r))*q;
	float n = fbm(p*2.0+vec2(fleck.x*49.0,2.0*u));
	float m = fbm(p*5.3+n*2.6-u*1.3);
	float grit = noise2(p*17.3+vec2(n*4.2+1.3*u,m*6.3));
	float f = 0.54*n+0.39*m+0.07*grit;
	float fringe = 0.19+0.84*f;
	float d = r-fringe;
	float opacity = (1.0-smoothstep(-0.54,0.13,d))*(0.17+0.73*f);
	opacity *= 0.26+0.86*smoothstep(0.26,0.64,f+0.12*(m-grit));
	opacity *= 1.0-smoothstep(0.79,1.0,r);
	float red = (1.0-smoothstep(0.0,0.6,u))*sat(0.39-state.y*q.x*0.99+f*0.29);
	float lit = sat(0.16+q.y*0.59+0.95*f-0.37*m+0.37*(fleck.y-0.5));
	vec3 dust = mix(vec3(0.026,0.025,0.032),vec3(0.251,0.246,0.26),lit*lit);
	dust += vec3(0.093,0.091,0.105)*u;
	dust += pigment*(0.23+0.84*m)*sq(red)*look.y;
	ALBEDO = dust;
	float edge = sat(0.83*f+0.37*(1.0-r));
	float disperse = 1.0-smoothstep(0.35+0.34*edge,0.83+0.17*edge,u);
	ALPHA = opacity*disperse*(1.0-0.74*u)*smoothstep(-0.16,0.45,state.z)*look.x;
}
