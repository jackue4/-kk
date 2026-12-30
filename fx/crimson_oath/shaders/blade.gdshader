shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// x is the inner red cut, y is the flare radius at 8m, z is the opening front, w is the blade filament.
void fragment(){
	float h=1.-UV.y;
	float y=h*extent.y;
	float x=(UV.x-.5)*extent.x;
	float t=clock;
	float s=sign(x);
	float k=y*.125;
	float span=.019+ctrl.y*(.68*k+.29*(1.-exp(-4.*k)));
	float surge=exp(-sq((k-ctrl.z)*2.4));
	// A rising pocket of compressed gas rolls along the two edges at slightly different phases.
	float curl=sin(k*5.3-t*5.8+s*.51+.32*sin(k*9.1-t*7.));
	span*=1.+surge*.53+.023*sin(k*7.-t*13.)+curl*.086*smoothstep(.03,.64,k);
	// The blade can be only a few centimetres across during compression.
	if (abs(x)>max(.15,span*2.8+.04)) { discard; }
	float a=fb(vec2(x*.61+4.3,y*.4-t*3.7));
	float b=fb(vec2(x*1.53+6.2,y*.93-t*7.));
	float bend=(a-.5)*.36+(b-.5)*.16;
	float pos=x/max(span,.001);
	float u=abs(pos);
	float side=s*3.1;
	float whorl=fb(vec2(u*4.3+side+.65*sin(4.*k-t*4.),4.8*k-t*5.1));
	float g=u+(whorl-.5)*.41+.095*sin(7.*k-t*9.+whorl*3.+side)*smoothstep(.05,.7,u);
	float painted=n2(vec2(g*14.6+side,k*3.6-t*4.7));
	float streak=n2(vec2((u+bend*.36)*39.+side,k*2.7-t*5.6));
	float bristle=n2(vec2((u+bend*.13)*88.-side,k*4.-t*6.));
	float core_width=ctrl.x*(.9+.098*sin(6.4*k-t*5.8)+.28*(a-.47));
	float damage=smoothstep(.28,.92,painted)*smoothstep(.53,.78,streak);
	float notch=u-core_width+(painted-.5)*.06+(b-.5)*.18+damage*.15;
	notch+=.09*(1.-smoothstep(0.,.58,k));
	float rim=g-.92+(painted-.5)*.115+(streak-.4)*.08;
	float breakup=smoothstep(.61,1.,h);
	rim+=breakup*(1.3+whorl)+.14*damage;
	notch-=breakup*.65;
	float mask=smoothstep(-.012,.015,notch);
	float edge=1.-smoothstep(-.028,.04,rim);
	float brush=1.-smoothstep(.69,.84,bristle)*smoothstep(.51,.73,streak)*.95;
	float hot=sat(1.19-1.37*u+painted*.5+.27*surge);
	vec3 white=mix(vec3(1.3,.082,.53),vec3(1.82,1.12,1.73),hot);
	vec3 c=white*mask*edge*brush;
	c+=mix(ROSE,PEARL,.45)*shape(notch,.046)*1.18;
	float fire=1.-smoothstep(.06,.6,rim-.74*(a-.41)-.45*(whorl-.5));
	c+=mix(RUBY,ROSE,smoothstep(.01,.73,whorl))*(fire*(1.-edge*.7))*mask*1.17;
	c+=mix(RUBY,vec3(.23,.0004,.016),.42+.48*(.5-b))*(1.-mask)*.61;
	c+=vec3(.32,.003,.031)*smoothstep(.75,.91,streak)*(1.-mask);
	c+=ROSE*.52*exp(-abs(rim)*4.)*mask;
	c+=PEARL*shape(u-.51,.25)*(1.-smoothstep(.0,.34,k))*mask*.68;
	c*=1.-.68*step(.86,bristle)*step(.61,painted)*smoothstep(.19,.49,u);
	c*=1.-smoothstep(.7,1.,h)*.95;
	c+=vec3(.78,.002,.079)*exp(-u*1.6)*.19;
	c+=PEARL*line(x,.013+.012*k)*ctrl.w*3.;
	c+=mix(ULTRA,ROSE,.45)*line(abs(x)-.044-.02*k,.006)*ctrl.w;
	float fade=(1.-smoothstep(.72,.97,h))*(1.-smoothstep(.79,1.,abs(UV.x*2.-1.)));
	float alpha=sat(1.-smoothstep(-.06,.12,rim))*min(1.,power);
	ALBEDO=c*fade*power;
	ALPHA=alpha*fade;
}
