shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
uniform float radius;
uniform float compression;
void vertex() {
	// The iris stays circular inside the solid, edge-on crescent.
	vec2 q = 2.0*UV-1.0;
	float k = length(MODELVIEW_MATRIX[0].xyz);
	vec3 v = MODELVIEW_MATRIX[3].xyz + vec3(q * radius * k * 1.65, 0.0);
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = v;
}
void fragment() {
	float time = path.x;
	vec2 p = (2.0*UV-1.0)*1.65;
	float r = length(p);
	float spin = -time*3.2+look.z;
	vec2 s = turn(spin+2.65*log(0.16+r))*p;
	vec2 flow = vec2(fbm(s*4.65+time*0.81),fbm(s*4.4-time*0.9+17.0))-0.5;
	vec2 q = s+flow*(0.19+0.32*r);
	float d = length(q);
	vec2 whirl = turn(2.8*d+0.2*sin(time*7.0))*q;
	float m = fbm(whirl*vec2(4.6,12.0)+flow*0.9);
	float fine = fbm(whirl*vec2(19.0,41.0)+flow*1.44);
	float a = atan(whirl.y,whirl.x+0.00001);
	float lane = sin(2.0*a-2.2*d-5.15*m+fine*1.6+1.2*sin(3.0*a+time));
	float ridges = 1.0-abs(fract(d*6.0+0.65*lane+flow.x*1.4)*2.0-1.0);
	float molten = smoothstep(0.20,0.89,0.44+0.39*lane+0.68*(m-0.48)+0.45*(fine-0.47));
	float horizon = r+0.14*(m-0.5)+0.045*(fine-0.55);
	float rim = band(horizon-0.84,0.012+0.017*m);
	float arc = smoothstep(0.36,0.81,m+0.23*sin(a*3.0+time*2.1));
	float swirl = (0.39+0.51*molten+0.36*ridges)*(1.0-smoothstep(0.14,0.63,d));
	float l = 0.016+0.14*m+0.29*molten+0.17*ridges+0.34*(fine-0.5);
	l += 0.48*swirl + 0.28*molten*bell(d-0.34,0.25)+0.28*bell(d,0.175);
	l -= 0.23*bell(horizon-0.68,0.09);
	l += compression*(0.37*molten+0.6*bell(r,0.36));
	vec3 body = colorize(l);
	body += (pigment*0.45+PEACH*0.9*arc)*rim;
	body += pigment*bell(horizon-0.85,0.09)*(0.11+arc*0.55);
	body += PEACH*pow(ridges,6.0)*molten*(0.13+0.74*swirl)*(1.0-smoothstep(0.12,0.77,r));
	float outer = 1.0-smoothstep(0.79,1.04,horizon);
	float corona = (1.0-smoothstep(0.65,1.57,horizon))*smoothstep(0.31,0.79,m+fine*0.17);
	ALBEDO = (body+pigment*corona*0.14)*look.y;
	ALPHA = sat((outer+corona*0.84)*look.x);
}
