shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
varying vec3 local;
varying float gaze;
varying float present;
varying float ground;
void vertex() {
	float theta = UV.x*TAU;
	float z = UV.y*path.w;
	float age = path.x-at_range(UV.y);
	float p = sat(age/1.32);
	float clearing = wake_decay(age,UV.y);
	float angle = theta+0.58*age+look.z;
	float radius = 2.12+(1.0-pow(1.0-p,2.4))*5.21;
	radius += 0.22*sin(angle*3.0+z*0.5)+0.09*sin(angle*11.0+age*3.1);
	radius += 0.36*clearing*sin(angle*4.0+0.75*z+1.8*age);
	vec2 radial = vec2(cos(theta),sin(theta));
	vec2 xy = radial*radius;
	xy.y *= 0.91;
	xy.y += clearing*clearing*(0.68+0.31*cos(angle*3.0+z*0.56));
	local = vec3(theta,z,age);
	present = smoothstep(0.0,0.12,age)*smoothstep(0.0,0.066,UV.y)*(1.0-smoothstep(0.924,1.0,UV.y));
	gaze = abs(normalize(MODELVIEW_MATRIX[2].xyz).z);
	VERTEX = vec3(xy+vec2(0.0,3.13),-z);
	ground = VERTEX.y;
}
void fragment() {
	float z = local.y;
	float t = local.z;
	float a = local.x+0.48*t+look.z;
	float base = z*0.287;
	float shutter = 0.65*cos(a)+0.29*sin(a*3.0+base*0.6);
	vec2 p = vec2(2.6*sin(a)-0.4*z,base+1.3*shutter-0.81*t);
	float large = fbm(p+look.z);
	float cloud = fbm(p*vec2(1.08,3.48)+vec2(1.7,2.3)*large+vec2(0.0,t*0.44));
	float fine = fbm(p*vec2(1.8,11.2)+vec2(cloud*1.7,large*7.7)+cloud*1.8);
	float d = large*0.4+cloud*0.47+fine*0.31;
	float k = 0.46*sin(a*4.0+0.34*z+t)+0.08*sin(a*13.0-t*0.31);
	float s = sin(base*8.0+2.0*sin(a+0.28*z)+d*5.0+k*3.9-t*2.0);
	float stria = pow(sat(0.5+0.5*s),4.0);
	float cracks = pow(1.0-abs(fract(2.41*d+0.28*k)*2.0-1.0),4.0);
	float billow = smoothstep(0.18,1.07,d+0.21*k+0.22*stria);
	float rim = abs(dot(normalize(cross(dFdx(VERTEX),dFdy(VERTEX))),VIEW));
	float film = mix(0.056,0.98,smoothstep(0.36,0.97,gaze));
	film *= mix(smoothstep(0.08,0.73,rim),1.0,smoothstep(0.76,0.98,gaze));
	float height = sin(local.x);
	float base_hot = 1.0-smoothstep(-0.57,0.45,height);
	float heat = sat(0.7*base_hot+0.38*(1.0-sat(t*1.4))+0.24*k);
	float red = (stria+0.42*cracks)*heat*0.83+0.11*heat;
	vec3 smoke = mix(INK,vec3(0.056,0.045,0.055),smoothstep(0.32,0.85,fine));
	smoke += pigment*(0.045*d+red)+PEACH*(0.27*sq(red));
	smoke += SILVER*(1.0-heat)*pow(sat(0.61*fine+cloud-0.43),4.0)*(0.67+0.58*stria);
	ALBEDO = smoke*look.y;
	float fade = smoothstep(0.0,1.45,abs(ground)+0.45*d);
	// Thin membranes break first. Dense filaments escape the moving edge as wisps.
	float decay = wake_decay(t,z/path.w);
	float density = sat(large*0.44+cloud*0.51+fine*0.38+stria*0.11-0.18);
	float holes = 1.0-smoothstep(density*0.52,density*0.52+0.48,decay);
	float coverage = sat((billow*0.81+smoothstep(0.32,0.73,large)*0.46+stria*0.25)*film*present*look.x);
	ALPHA = fade*coverage*holes*(1.0-0.63*decay);
}
