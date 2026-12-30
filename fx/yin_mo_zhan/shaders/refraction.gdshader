shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
#include "pulse.gdshaderinc"
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform float warp = 1.0;
void fragment() {
	float a = polar.x;
	float v = polar.y;
	vec2 u = vec2(cos(a),sin(a));
	float dt = age*2.9;
	float f = fbm(u*5.0 + vec2(v*3.8-dt,number+look.z));
	float g = noise2(u*36.0+vec2(v*4.0-dt,3.0*f));
	float q = v+(f-0.5)*0.12+(g-0.5)*0.034;
	float turns = sin(32.0*q-1.8*f-2.0*dt);
	float hi = band(q-0.715,0.02);
	float front = bell(q-0.72,0.141);
	float back = bell(q-0.43,0.12);
	float power = 0.3+0.7*smoothstep(0.0,0.75,f);
	float offset = 0.54*turns+0.86*front*(1.0+g)-0.69*back+0.5*hi;
	float intensity = mode==1 ? 0.61 : 1.0;
	float m = smoothstep(0.03,0.37,v)*(1.0-smoothstep(0.78,1.0,v));
	vec2 tangent = vec2(-radial.y,radial.x);
	vec2 bend = radial*offset+tangent*((g-0.5)*1.1+0.35*turns);
	vec2 shift = bend*intensity*power*m*warp*(0.014+0.011*front);
	shift.x *= VIEWPORT_SIZE.y/VIEWPORT_SIZE.x;
	vec2 uv = clamp(SCREEN_UV+shift,vec2(0.001),vec2(0.999));
	vec3 c = texture(scene,uv).rgb;
	c.r = texture(scene,uv+shift*0.085).r;
	c.b = texture(scene,uv-shift*0.105).b;
	c *= 1.0+intensity*(0.26*turns+0.2*hi);
	c *= mix(vec3(1.0),vec3(1.0,0.58,0.54),front*intensity);
	ALBEDO = c;
	ALPHA = sat(m*mask*look.x*min(1.0,warp*1.42)*0.96);
}
