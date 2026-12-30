shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
#include "common.gdshaderinc"
#include "pulse.gdshaderinc"
void fragment() {
	float t = path.x;
	float v = polar.y;
	float a = polar.x+number*2.63+look.z;
	float u = a+t*1.42;
	vec2 p = vec2(cos(u),sin(u));
	float f = fbm(p*3.4+vec2(number+t,v*1.76));
	float tear = fbm(p*9.3+vec2(f*3.0,v*4.25-age*2.55));
	float score = fbm(vec2(sin(a*2.0)*3.0-t*1.3,v*24.0+tear*2.3+number*9.7));
	float weight = smoothstep(0.32,0.84,f*0.69+tear*0.36+0.18*sin(a*3.0+age*4.1));
	float delta = v-0.728+(f-0.5)*0.137+(tear-0.48)*0.105+(score-0.5)*0.06;
	float main = band(delta,0.012+weight*0.097);
	float curved = band(delta+0.22-0.09*f,0.009+weight*0.031);
	float fringe = band(delta-0.081*weight,0.0077)+0.49*band(delta+0.084,0.006);
	float soot = bell(delta+0.08,0.17)*smoothstep(0.12,0.89,score+0.29*tear);
	float red = 0.27+0.42*sin(a*2.0+number+age*2.3)+0.51*tear;
	float level = 0.14+0.53*sat(red)+0.21*score;
	vec3 shade = colorize(level);
	float white = smoothstep(0.62,0.84,tear*0.38+0.7*score);
	vec3 highlight = mix(pigment*1.28+PEACH*0.23,SILVER*1.49,white);
	float opacity = 0.85;
	if (mode == 1) {
		opacity = (0.34+0.66*face)*0.88;
		shade = mix(INK,colorize(level),0.23+0.77*sat(1.0-age*1.49));
	} else if (mode == 0) {
		opacity = 0.65;
	} else {
		shade += pigment*0.46*sq(1.0-sat(age*1.7));
	}
	float paint = main+curved*0.75+soot*0.65;
	float line = fringe*smoothstep(0.14,0.8,weight+0.16*score);
	ALBEDO = (shade+highlight*line*(0.56+0.89*white))*look.y;
	ALPHA = sat((paint*weight*0.93+line*0.78)*look.x*opacity*mask);
}
