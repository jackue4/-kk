shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
#include "common.gdshaderinc"
uniform float unfold;
varying vec2 blade;
varying float surface;

void vertex() {
	float h = UV.x*2.0-1.0;
	float edge = UV.y*1.53-0.19;
	float b = 1.0-sqrt(max(0.0,1.0-h*h*0.995));
	float lobe = 1.0-abs(h)*0.33;
	float rush = path.x*7.0;
	float s = sign(UV2.x-0.5);
	float gust = 0.09*sin(h*9.7-rush+0.5)+0.04*sin(h*21.5+rush);
	float z = 0.045 + 4.42*b + 0.27*h + gust*b + 0.074*gust;
	float chord = (3.85*lobe+0.13)*pow(max(0.0,1.0-h*h),0.46);
	float y = 4.38*h;
	if (UV2.x < 1.5) {
		z += edge*chord;
		y += edge*(0.33*sin(h*5.0+rush*0.5)+0.34*h);
		float bulge = min(1.0,max(0.0,edge)*5.0);
		float x = s * (0.045+bulge*(0.33+0.3*gust))*(1.0-h*h)
		        + edge*0.12*sin(h*7.0-rush);
		VERTEX = vec3(x, y, z);
	} else {
		// Connect both faces over a bevel visible in a view down the flight axis.
		edge = abs(UV.y-0.5)*0.23;
		float x = (2.0*UV.y-1.0)*(0.235+0.19*gust)*(1.0-h*h);
		VERTEX = vec3(x,y,z+edge*chord-0.003);
	}
	VERTEX.y *= unfold;
	VERTEX.z *= 0.48+0.52*unfold;
	blade = vec2(h, edge);
	surface = UV2.x;
}

void fragment() {
	float t = path.x;
	float h = blade.x;
	float e = blade.y;
	float tip = 1.0-smoothstep(0.875,1.0,abs(h));
	vec2 p = vec2(e*2.8-t*4.9, h*7.0+look.z);
	float smoke = fbm(p+vec2(0.0,0.27*sin(h*11.0+e*5.0-t*6.2)));
	float ripple = fbm(p*vec2(1.3,3.3)+smoke*2.4);
	float grain = fbm(p*vec2(1.9,8.4)+ripple*1.5);
	float flow = (smoke-0.5)*0.073+(ripple-0.5)*0.032+(grain-0.5)*0.009;
	float d = e-flow*(1.0+e*3.4);
	float wave = sin(h*4.5+1.25*sin(t*4.0)+0.9);
	float glint = smoothstep(0.06,0.89,0.21*wave+0.9*smoke+0.6*ripple-0.13);
	float lip = band(d-0.008,0.008+0.007*glint);
	float bevel = bell(d-0.035,0.066+0.029*glint);
	float streak = band(d-0.098-0.056*smoke,0.004)*glint;
	float field = 0.35*smoke+0.44*ripple+0.21*grain;
	float veins = pow(sat(1.0-abs(field-0.55)*7.9),4.0);
	float ragged = 1.0-smoothstep(0.03,0.46,d-0.26-(field-0.5)*1.86);
	float hide = smoothstep(-0.034,0.001,d)*ragged;
	float veil = bell(d,0.104)*(0.37+0.56*glint);
	float l = 0.065+0.26*field+0.17*grain+0.21*veins+0.18*glint;
	l += bevel*0.33-0.31*bell(d-0.225,0.105)+0.17*bell(d-0.43,0.18);
	vec3 c = colorize(l);
	c += pigment*(lip*1.91+bevel*0.33+streak*1.2);
	c += PEACH*(lip*(0.29+1.9*glint)+streak*0.4+bevel*glint*glint*0.45);
	c += pigment*0.3*bell(d,0.116);
	if (surface>1.5) {
		c = colorize(0.34+0.58*glint+0.34*veins) + pigment*0.38+PEACH*bell(e-flow,0.017)*(0.35+glint*1.84);
		hide = 1.0;
	}
	ALBEDO = c*look.y;
	ALPHA = sat(look.x*tip*max(hide*(1.0-smoothstep(0.3,1.28,e)),veil+lip));
}
