shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
// The trailing edge is the blade position a few frames ago. During the
// acceleration this sheet grows in world space instead of following the camera.
varying float intensity;
varying vec2 sweep;
void vertex() {
	float h = UV.x*2.0-1.0;
	float age = UV.y;
	float dt = path.x-age*0.184;
	float prev = path.w*run(dt/path.y);
	float gap = path.z-prev;
	float arc = 1.0-sqrt(max(0.0,1.0-h*h*0.995));
	float y = h*(4.32-0.69*age)+0.12*age*sin(age*9.0+path.x*26.0);
	float z = 0.04+4.36*arc+0.27*h+gap;
	float side = UV2.x<0.5 ? -1.0 : 1.0;
	float radius = (0.16+sin(PI*age)*0.46)*(1.0-h*h);
	float x = side*radius+sin(9.0*age+h+dt*13.0)*0.14;
	VERTEX = vec3(x,y,z);
	float d = sat(dt/path.y);
	float velocity = path.w/path.y*slope_at(d);
	intensity = smoothstep(14.0,81.0,velocity)*smoothstep(0.0,0.08,dt);
	intensity *= 1.0-smoothstep(path.y-0.002,path.y+0.016,dt);
	sweep = vec2(h,age);
}
void fragment() {
	float h = sweep.x;
	float u = sweep.y;
	float t = path.x;
	vec2 p = vec2(u-t*2.5,h*3.62);
	float f = fbm(p*vec2(3.3,2.18)+look.z);
	float n = fbm(vec2(p.x*2.1,p.y*13.4+f*2.1));
	float grain = fbm(p*vec2(2.8,29.0)+n*1.85);
	float w = f*0.44+n*0.35+grain*0.21;
	float streak = smoothstep(0.45,0.77,0.62*n+grain*0.46);
	float e = u+0.043*(w-0.48);
	float echo = band(e-0.144,0.009)+band(e-0.343,0.008)*0.65+0.41*band(e-0.685,0.011);
	float arc = bell(e-0.135,0.049)+0.46*bell(e-0.315,0.047);
	float center = bell(h,0.28);
	float sheath = bell(abs(h)-0.36,0.07)+bell(h,0.043);
	float flare = echo*0.63+0.26*arc+1.05*streak+sheath*0.57;
	vec3 c = colorize(0.09+0.87*w-0.27*center+0.35*streak);
	c += pigment*(0.92*flare+0.06)+PEACH*(0.72*streak*arc+0.34*sq(flare));
	float a = (0.43+0.41*w+0.31*center+0.37*echo)*pow(sat(1.0-u),1.19);
	a *= (1.0-smoothstep(0.55,1.0,abs(h)+0.24*(0.49-f)));
	ALBEDO = c*look.y;
	ALPHA = sat(a*look.x*intensity);
}
