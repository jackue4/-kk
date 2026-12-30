// SCN-05. The texture holds the first exposed hitting height in metres.
// Wrap with world-space coordinates so a one-cell move only changes a rim.
uniform highp sampler2D hb_rain_table : filter_nearest, repeat_disable;
uniform vec2 hb_rain_centre=vec2(-100000.);
const float HB_RAIN_STEP=2.25;
float hb_rain_at(vec2 cell) {
	return texelFetch(hb_rain_table,ivec2(mod(cell,17.)),0).r;
}
float hb_rain_valid(vec2 at) {
	vec2 q=abs(at-hb_rain_centre);
	return 1.-smoothstep(7.78,8.46,max(q.x,q.y));
}
float hb_roof(vec2 at) {
	vec2 cell=floor(at);
	vec2 f=fract(at);
	vec2 x=vec2(1.,0.);
	vec2 z=vec2(0.,1.);
	vec4 h=vec4(hb_rain_at(cell),hb_rain_at(cell+x),hb_rain_at(cell+z),hb_rain_at(cell+x+z));
	// A sloping surface can be interpolated. At a kerb or roof edge take
	// the closest measured surface, avoiding rings halfway up a wall.
	vec2 nearest=step(vec2(.5),f);
	float low=mix(mix(h.x,h.y,nearest.x),mix(h.z,h.w,nearest.x),nearest.y);
	vec4 t=mix(h,vec4(low),step(vec4(.62),abs(h-low)));
	return mix(mix(t.x,t.y,f.x),mix(t.z,t.w,f.x),f.y);
}
