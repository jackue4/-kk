shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
#include "common.gdshaderinc"
uniform float age;
uniform float length_m;

void vertex() {
	// World-space vertical cut. Face the viewer only about the local up axis.
	vec3 y = normalize(MODELVIEW_MATRIX[1].xyz);
	vec3 side = cross(y,-MODELVIEW_MATRIX[3].xyz);
	vec3 x = length(side)<0.00001 ? vec3(1.0,0.0,0.0) : normalize(side);
	float unit = length(MODELVIEW_MATRIX[1].xyz);
	vec2 q = UV*2.0-1.0;
	q.y += 0.09*sin(age*17.0)*q.x;
	q.x += q.y*(0.073+age*0.095);
	VERTEX = MODELVIEW_MATRIX[3].xyz+(x*q.x+y*q.y)*length_m*unit;
	MODELVIEW_MATRIX = mat4(1.0);
}
void fragment() {
	vec2 p = 2.0*UV-1.0;
	float dt = max(age,0.0);
	float r = length(p);
	vec2 axis = p/max(r,0.001);
	float v = dt*6.7;
	float flash = 1.0-smoothstep(0.0,0.127,dt);
	float jag = fbm(p*6.4+axis*1.79-v);
	float forks = fbm(axis*18.7+p*1.57+vec2(jag,0.4*v));
	float ray = pow(sat(1.0-abs(forks-0.57)*6.7),3.0);
	float alive = smoothstep(0.13,0.73,noise2(axis*28.0+look.z));
	float dust = bell(r,0.31)*smoothstep(0.21,0.65,jag-0.15*dt);
	float q = p.x+0.036*(jag-0.5)*abs(p.y);
	float thin = band(q,0.002+0.012*flash);
	float spine = bell(q,0.024+0.08*flash);
	float slit = (thin+spine*0.65)*(1.0-smoothstep(0.27,0.985,abs(p.y)));
	float core = bell(r,0.059+0.105*flash);
	float rays = alive*ray*bell(r,0.47)*(0.5+0.55*flash);
	float lens = bell(p.y,0.004+0.009*flash)*bell(p.x,0.42)*flash;
	float ring = r-0.045-0.59*(1.0-exp(-dt*14.2))+(jag-0.5)*0.079;
	float rim = band(ring,0.008)*smoothstep(0.29,0.75,forks);
	float dark = bell(ring,0.046)*(0.6+0.53*jag);
	float power = (slit+core+0.5*rays+lens+rim);
	vec3 c = pigment*(1.98*power+0.17*dust)+PEACH*(1.9*sq(power)+0.44*rays);
	c = mix(c,INK,0.78*dark*(1.0-sat(1.2*power)));
	float a = sat(1.17*power+dust*0.81+dark*0.56);
	ALBEDO = c*look.y;
	ALPHA = look.x*a*(1.0-smoothstep(0.72,0.99,r));
}
