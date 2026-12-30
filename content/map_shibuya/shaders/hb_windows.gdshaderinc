// Printed sheets carry colour, cut-outs and relief, never pre-multiplied alpha.
// A shared floor of the street atlas is subdivided into eight 192 px room faces.
uniform sampler2DArray folio : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray parlor : filter_linear_mipmap_anisotropic, repeat_disable;

vec2 hb_recess(vec3 dir,vec3 n) {
	// Local X is the horizontal storefront tangent. Local Y points down the pane.
	return vec2(dot(dir,vec3(n.z,0.,-n.x)),-dir.y)/max(.48,-dot(n,dir));
}

float hb_dwell(vec2 cell,vec2 plot) {
	vec3 p3=fract(vec3(cell.x+plot.y,cell.y,plot.x+cell.y)*vec3(.1731,.1397,.1427));
	p3+=dot(p3,p3.yzx+22.12);
	return fract((p3.x+p3.y)*p3.z);
}

// A separate colour and occupant for each opening. Never select a room from
// changing fragment positions; the room index must stay constant across the pane.
void hb_room(inout vec3 col,inout vec3 light,int style,vec2 s,vec2 dx,vec2 dy,
	vec3 dir,vec3 n,float tone,float glass,float night_k,float d,bool far_tier) {
	float k=glass*smoothstep(.04,.21,glass);
	if(k<.012)return;
	bool office=(style==0 || style==1 || style==2 || style==7 || style==9 || style==10 || style==11);
	float on=smoothstep(.548,.653,tone)*night_k;
	vec3 warm=mix(vec3(.985,.725,.415),vec3(.661,.812,.947),step(.85,tone));
	vec3 base=warm*(.43+.50*col.r);
	if(!far_tier && d<124.) {
		float room=floor(fract(tone*17.981)*16.)+(office?16.:0.);
		vec2 cell=vec2(mod(room,4.),mod(floor(room*.25),2.));
		vec2 window=s*vec2(1.024,1.09)-vec2(.012,.041);
		vec2 st=clamp(window+hb_recess(dir,n)*vec2(.089,.137),vec2(.048),vec2(.952));
		vec2 scale=vec2(.25,.5);
		vec4 inside=textureGrad(parlor,vec3((cell+st)*scale,12.+floor(room/8.)),dx*scale,dy*scale);
		float gradient=1.-smoothstep(54.,124.,d);
		float recess=gradient*k*(office?.76:.925)*mix(.66,1.,night_k);
		vec3 detail=inside.rgb*mix(vec3(1.02,1.14,1.24),vec3(1.),night_k);
		col=mix(col,detail,recess*(.864+.133*inside.a));
		base=mix(base,warm*(vec3(.064)+1.28*inside.rgb),gradient*.93);
	}
	light+=base*on*k;
}
