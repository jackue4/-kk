shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// Torn conical shroud around a narrow, almost white, double helix.
// Signed age of the extra surge. Negative values leave the steady plume untouched.
uniform float wave_age = -1.0;
void fragment(){
	float h=1.-UV.y;
	float y=h*extent.y;
	float x=(UV.x-.5)*extent.x;
	float t=clock;
	float k=y*.13;
	float f=fb(vec2(x*.79+2.,y*.49-t*3.9));
	float b=fb(vec2(x*1.37,y*1.23-t*6.3)+f*1.8);
	float width=(.92+2.76*exp(-k*1.40)+.46*exp(-k*4.))*ctrl.x;
	float surge=exp(-sq((k-ctrl.y)*2.11));
	width*=1.+.31*surge+.113*sin(7.*k-7.5*t);
	// The inner helix stays in motion. Its hot outer sheath balloons from bottom to top.
	float head=wave_age*4.64-.045;
	float active_wave=ctrl.w*smoothstep(.0,.048,wave_age)*(1.-smoothstep(.39,.78,wave_age));
	float front=k-head+.095*(f-.5)+.074*(b-.5);
	float fire_wave=active_wave*exp(-sq(front*2.78));
	width*=1.+.486*fire_wave;
	float u=x/max(width,.025);
	if(abs(u)>4.28 || h>ctrl.z+.12){ discard; }
	float a=y*.91-t*4.4+.27*sin(y*1.2-t*3.8);
	float spiral=sin(a)*.64;
	float distortion=.061*(f-.5)+.116*(b-.5);
	float q=u+distortion+.064*sin(k*6.-t*6.);
	float flow=fb(vec2(q*8.+f*1.46+spiral,k*4.-t*4.7));
	float streak=n2(vec2(35.*(q+distortion*.21),y*.88-t*5.1));
	float edge=abs(q)-.87+(flow-.5)*.25+(f-.5)*.24+.051*(streak-.5);
	float mantle=1.-smoothstep(-.085,.068,edge);
	float filament=1.-smoothstep(.02,.19,abs(q-.36*spiral)+.06*(flow-.5));
	float center=shape(q,.19+.105*flow);
	float hot=shape(q+.12*spiral,.126+.059*b);
	float fold=shape(q-spiral+distortion,.072+.122*flow)*(.62+.38*cos(a));
	float fold2=shape(q+spiral,.025+.102*flow)*(.65-.32*cos(a));
	vec3 c=mix(RUBY,ROSE,flow*.86)*mantle*(.13+.21*streak+.59*flow);
	c+=RUBY*(.32+.21*surge)*exp(-abs(edge)*2.69);
	c+=mix(ROSE,PEARL,.34)*shape(edge,.048)*(.44+.74*flow);
	c+=mix(ULTRA,ROSE,.54)*shape(edge-.09,.11)*smoothstep(.35,.71,b);
	c+=ROSE*(.4+1.28*flow)*shape(q,.78);
	c+=PEARL*(center*(1.3+.38*flow)+hot*1.62+filament*.71+fold*1.23+fold2*.92);
	c+=PEARL*.61*smoothstep(.79,.94,streak)*mantle;
	float inside=shape(q-.42*sin(8.1*k-4.1*t),.047+.032*flow);
	c+=mix(PEARL,ROSE,.14)*inside*mantle*1.18;
	c+=ROSE*surge*mantle*.39;
	c+=ULTRA*(.26*shape(edge-.05,.29)+.21*mantle*flow)*flow;
	float curl=shape(front,.086+.12*flow);
	c+=ROSE*fire_wave*shape(edge-.05,.4)*(.72+.57*streak);
	c+=mix(ROSE,PEARL,.53)*curl*active_wave*shape(edge,.29)*1.29;
	c+=PEARL*fire_wave*.52*shape(q-.39*spiral,.39);
	float flame=1.-smoothstep(ctrl.z-.36,ctrl.z,h+.15*(flow-.5)+.07*(b-.5)+.19*abs(q));
	float fade=(1.-smoothstep(.73,1.,h))*flame*(1.-smoothstep(.72,1.,abs(UV.x*2.-1.)));
	ALBEDO=c*power*fade;
	ALPHA=fade*sat(mantle*.64+center)*sat(power);
}
