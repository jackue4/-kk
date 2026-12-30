shader_type spatial;
render_mode unshaded, cull_disabled, blend_premul_alpha, depth_draw_never, fog_disabled;
#include "sheet.gdshaderinc"
#include "common.gdshaderinc"
// Independent convection fronts for the early wick and the much larger sword.
// ctrl: blade span, wick radius, change of physical scale, pressure pulse.
void fragment(){
	float y=(1.-UV.y)*extent.y;
	float x=(UV.x-.5)*extent.x;
	float scale=mix(1.,3.75,ctrl.z);
	float h=y/scale;
	float k=y*.125;
	float t=clock;
	float blade=ctrl.x*(.68*k+.29*(1.-exp(-4.*k)));
	float width=ctrl.y*(.36+.72*(1.-exp(-3.*h)))+blade;
	float u=abs(x)/max(width,.018);
	if(u>=2.82 || u<=.16 || UV.y<.01) { discard; }
	float side=sign(x);
	float rise=log(1.+h*.58)*3.4;
	// Keep the vortices attached as they climb. The hot core outruns the cool edge.
	float adv=rise-t*5.45;
	float slow=rise-t*3.45;
	vec2 cell=vec2(u*2.24+side*7.4,adv*1.03);
	float bend=n2(cell*.79+vec2(.33,1.2))-.5;
	float gust=n2(vec2(side*3.+t*.67,slow*.68))-.5;
	vec2 flow=cell+vec2(bend*1.46+.53*gust, .67*bend+.56*u);
	float fold=fb(flow*vec2(1.24,.94));
	float lip=fb(flow*vec2(2.35,1.46)+vec2(fold*1.75,-fold*1.23));
	float curl=n2(vec2(u*3.17+side*5.+2.1*fold,slow*1.29-bend*1.4));
	float vein=n2(vec2(u*13.+bend*4.+lip*2.,adv*1.53+side*24.));
	float streak=fb(vec2(u*6.31+side*12.+fold*2.73+2.1*bend,adv*1.46+lip*.91));
	float fuel=1.26-u+.91*gust+1.37*(fold-.47)+1.14*(lip-.5)+.9*(curl-.52)+.29*(streak-.46)+.17*(vein-.5);
	float tear=smoothstep(.52,.83,streak)*smoothstep(.35,.87,u);
	fuel-=tear*.75;
	fuel-=smoothstep(1.1,4.5,h)*.7*(1.-ctrl.z);
	fuel+=ctrl.w*.25;
	float sheath=smoothstep(-.22,.29,fuel);
	float cut=smoothstep(-.024,.03,fuel);
	float white=smoothstep(.41,.64,fuel)*smoothstep(.14,.7,fold+.23*vein);
	float rim=shape(fuel-.03,.093);
	float lace=shape(fuel-.24,.043)*smoothstep(.39,.7,lip);
	float smoke=shape(fuel,.73);
	vec3 col=RUBY*(.37*sheath+.136*smoke+.35*cut);
	col+=mix(RUBY,ROSE,.51+.49*lip)*cut*(.27+fold*.84);
	col+=mix(ROSE,PEARL,.31)*rim*(.1+lip*.47)+PEARL*lace*.64;
	col+=mix(ROSE,PEARL,.44)*white*(.26+.59*vein);
	col+=ULTRA*smoke*sq(1.-sheath)*(.11+.36*curl);
	col*=1.-.45*tear;
	float edge=(1.-smoothstep(2.05,2.82,u))*(1.-smoothstep(.76,1.,abs(UV.x*2.-1.)));
	float fade=smoothstep(0.,.13,h)*(1.-smoothstep(.66,.99,1.-UV.y));
	float empty=smoothstep(.16,.77,u);
	// Coarser tongues survive the speed ramp. Cells peel away where the flame is starved.
	float ridged=1.-smoothstep(.03,.16,abs(streak-.61));
	float ragged=1.-smoothstep(.41,.95,tear*1.3+.4*ridged);
	float mask=fade*edge*empty*mix(1.,.21+.79*ragged,smoothstep(.12,.82,u));
	ALBEDO=col*power*mask;
	ALPHA=sat(power*mask*sheath*.63);
}
