// Two triangles per zelkova past the last 3D foliage level. Reuse the real
// root transform, seasonal hash and the outer forest's coverage/normal atlas.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/city/hb_cap.gdshaderinc"

uniform sampler2D grove : filter_linear_mipmap, repeat_enable;
uniform vec2 horizon = vec2(400.,700.);
uniform vec3 lit = vec3(1.13,1.105,1.065);
uniform vec3 shade = vec3(.635,.715,.875);
uniform vec3 sun_dir = vec3(.5,.65,.5);
uniform vec3 mist = vec3(.665,.84,.985);
uniform float night = 0.;
// 正值使用市区氛围和原行道树的缩退半径。负值是晴湾林地。
uniform float street_blossom = -1.;
varying flat vec4 seed;
varying flat vec4 beam;
varying flat vec3 weather;
varying vec2 disk;

void vertex() {
	vec3 origin=MODEL_MATRIX[3].xyz;
	vec3 ray=origin-CAMERA_POSITION_WORLD;
	float reach=length(ray);
	float spread=length(MODEL_MATRIX[0].xyz);
	float rise=MODEL_MATRIX[1].y;
	bool urban=street_blossom>=.0;
	if (rise<.0001 || spread<.0001) {
		// A destroyed tree uses a zero transform. Keep its triangle degenerate.
		rise=0.; spread=.0;
	}
	float start=smoothstep(horizon.x-43.,horizon.x-16.,reach);
	float width=start*(1.-smoothstep(1520.,1940.,reach));
	if(urban) {
		width*=smoothstep(36.,78.,CAMERA_POSITION_WORLD.y)*(1.-smoothstep(1000.,1450.,reach));
	}
	vec2 locate=floor(origin.xz*2.);
	float allele=fract(dot(locate,vec2(.0777319,.2681391)));
	float gene=fract(dot(locate,vec2(.754877667,.569840296)));
	float orchard=max(.0,sin(origin.x*.044+origin.z*.022)*cos(origin.z*.071));
	float flower=urban ? street_blossom : .035+orchard*orchard*.28;
	float blossom=1.-step(flower,fract(sin(dot(locate,vec2(12.9898,78.233)))*43758.5453));
	float wave=.5+.25*sin(origin.x*.080-origin.z*.038)+.25*cos(origin.z*.059);
	float lime=clamp(.12+.64*wave+.35*(gene-.46),.0,1.);
	seed=vec4(allele,gene,lime,blossom);
	float dive=clamp(-ray.y/max(1.,reach),.0,1.);
	float tilt=sqrt(1.-dive*dive);
	vec2 xy=UV-vec2(.5);
	vec3 horizontal=INV_VIEW_MATRIX[0].xyz;
	vec3 upright=INV_VIEW_MATRIX[1].xyz;
	float apex=5.59*rise*(.917+.179*allele);
	float tall=mix(3.54*rise,3.69*spread,dive);
	float broad=(4.09-.67*allele)*spread;
	// As the camera climbs the projected trunk retracts into the crown.
	disk=vec2(xy.x*2.,xy.y*2.*(1.-tilt)+((1.-UV.y)*(tall+apex)-apex)*tilt/max(.0001,tall));
	vec3 center=origin+vec3(0.,apex,0.);
	vec3 v=center+width*(disk.x*broad*horizontal+disk.y*tall*upright);
	vec3 direction=v-CAMERA_POSITION_WORLD;
	float range_m=horizon.y*.915;
	float compress=!urban && reach>range_m ? (range_m+horizon.y*.07*(1.-range_m/reach))/reach : 1.;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(CAMERA_POSITION_WORLD+direction*compress,1.);
	beam=vec4(sun_dir*mat3(INV_VIEW_MATRIX),tilt);
	float moisture=1.-exp(-max(reach-105.,.0)*.00030);
	if(urban) { moisture=max(moisture,.30*smoothstep(241.,1024.,reach)); }
	weather=vec3(moisture,min(2.78,reach*.00141),width);
}

void fragment() {
	vec2 q=disk;
	q.x+=seed.x*(q.y+.09)*.182;
	float r=dot(q,q);
	vec4 leaf=textureLod(grove,vec2(seed.y,seed.x)+q*.055,weather.y);
	float tuft=.143*sin(q.x*4.99+seed.y*6.28)*sin(q.y*5.29+seed.x*6.28);
	float edge=.616+.237*leaf.b+tuft;
	vec3 color;
	if(r>edge) {
		if(q.y>-.56 || abs(disk.x)>.044 || beam.w<.426) {discard;}
		color=vec3(.274,.242,.197);
	} else {
		vec3 n=normalize(vec3(q+(.21*leaf.rg-.105),sqrt(max(.036,1.-r))));
		float lightness=.15*leaf.a+leaf.b*.26+.46*dot(n,beam.xyz)+.248*q.y;
		float bright=.64*smoothstep(.035,.362,lightness)+.36*smoothstep(.437,.73,lightness);
		vec3 deep=mix(vec3(.22,.46,.26),vec3(.34,.54,.22),seed.z);
		vec3 top=mix(vec3(.50,.76,.36),vec3(.70,.86,.34),seed.z);
		color=mix(deep,top,bright)*(.85+.22*seed.y);
		color=mix(color,mix(vec3(.86,.56,.69),vec3(1.,.88,.92),bright),seed.w);
		color*=.871+.214*leaf.b;
	}
	color*=mix(shade,lit,.834-.54*night)*(1.-.25*night);
	color=mix(color,mix(mist*vec3(.95,.985,1.),vec3(.122,.179,.302),night*.87),weather.x);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO=color;
#else
	ALBEDO=pow(max(color,vec3(.0)),vec3(2.2));
#endif
	HB_CAP_GLOW
}
