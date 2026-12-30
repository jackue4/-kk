shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
uniform float age;
uniform float span;
uniform int kind;
void vertex() {
	float k = length(MODELVIEW_MATRIX[0].xyz);
	vec2 xy = (UV*2.0-1.0)*span*k;
	VERTEX = MODELVIEW_MATRIX[3].xyz + vec3(xy,0.0);
	MODELVIEW_MATRIX = mat4(1.0);
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float u = sat(age);
	float r = length(p);

	float twist = 0.33*sin(4.24*r-u*4.0)+0.66*(1.0-u);
	vec2 q = turn(twist+look.z+float(kind)*1.53)*p;
	vec2 dir = q/max(r,0.0001);
	float gate = 1.0-smoothstep(0.62,1.0,r);
	float f = fbm(q*4.6+dir*0.78-vec2(u*2.73,1.27*u));
	float wash = fbm(q*vec2(5.3,7.0)+vec2(f,f-0.5)*3.0+dir*(0.81-u*2.7));
	float plume = fbm(q*13.7+wash*3.7+dir*2.82+u*2.6);
	float corr = f*0.54+wash*0.31+plume*0.15;
	float fan = fbm(dir*6.7+0.82*wash+q*1.2);
	float caustic = 1.0-abs(fract(wash*1.43+0.31*f+plume*0.18)*2.0-1.0);
	float rib = pow(caustic,6.0);
	float d = r+0.41*(corr-0.5)+0.35*(fan-0.5);
	float film = 1.0-smoothstep(0.07,0.81,d);
	float heart = bell(r,0.265);
	float voids = smoothstep(0.27,0.75,plume+0.25*wash);
	float ray = pow(sat(1.0-abs(fan-0.53)*6.11),4.0);
	float fringe = smoothstep(0.38,0.79,fan+0.22*plume-0.14*wash);
	float jolt = 1.0-smoothstep(0.0,0.73,u);
	float density = film*(0.29+voids*0.83)+0.32*ray+rib*0.53;
	float l = 0.13+0.45*wash+0.26*fringe+0.29*rib+0.14*ray;
	l += jolt*(0.38*heart+0.38*film+0.14*fringe)-0.21*u;
	vec3 c = colorize(l)+pigment*(0.39*film+0.71*ray)*jolt;
	if (kind==0) {
		float charge = look.w;
		float flash = 1.0-smoothstep(0.0,0.24,path.x);
		density *= (0.71+0.24*voids)*smoothstep(0.0,0.29,charge);
		c = colorize(0.061+0.55*corr+0.46*fringe+0.46*rib*charge-0.2*voids);
		c += pigment*(0.24*film*flash+0.26*ray);
	} else {
		c += PEACH*(0.53*ray+0.6*sq(rib))*jolt*(0.26+film);
	}
	ALBEDO = c*look.y;
	ALPHA = sat(density*film*1.57*look.x)*gate;
}
