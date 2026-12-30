shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
void fragment(){
	vec2 p=vec2(UV.x-.5,1.-UV.y)*extent;
	float t=clock;
	float f=fract(p.y/.29-t*.94);
	float mask=smoothstep(.02,.38,p.y)*(1.-smoothstep(1.16,1.71,p.y));
	vec2 q=vec2(p.x*1.17,(f-.5)*.29);
	float d=length(q)-.106;
	float glyph=line(d,.0046)+shape(d,.017)*.26;
	float echo=shape(d,.062)*.22;
	vec3 c=PEARL*glyph*2.+ULTRA*echo;
	c+=vec3(.13,.12,1.)*(line(abs(p.x)-.082,.003)+.56*line(abs(p.x)-.064,.002));
	ALBEDO=c*power*mask;
	ALPHA=1.;
}
