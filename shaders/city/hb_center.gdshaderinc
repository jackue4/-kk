// Old town skyline, diffuse access to the sky and shop lights. Grid = two metres.
// Sample along the reflected eye ray in the *patched* neighbourhood. No screen copy,
// additional camera, real-time lights or dependence on the sky cubemap.
uniform sampler2D hb_center : filter_linear, repeat_disable;
uniform float hb_center_on = 0.0;

vec4 hb_at(vec2 p) {
	return textureLod(hb_center, p * (1.0 / 2048.0) + .5, 0.0);
}

vec3 hb_mirror(vec3 p, vec3 ray, vec3 original, float fres, float night, float dist) {
	if (hb_center_on < .5 || dist > 260.0) {
		return original;
	}
#ifdef HB_LITE
	// PF-182 弱显卡档：按视线高低混天色和对面楼的颜色，不沿反射方向取样。
	float up = smoothstep(.10,.26,ray.y+.16*abs(fract((p.x+p.z)*.031)-.5));
	vec3 flat_sky = mix(mix(vec3(.57,.74,.89),vec3(.66,.81,.93),smoothstep(-.10,.32,ray.y)),
		mix(vec3(.72,.89,.99),vec3(.36,.65,.93),smoothstep(-.025,.68,ray.y)),up)+vec3(.107,.121,.13)*fres;
	flat_sky *= mix(vec3(1.),vec3(.215,.265,.40),night);
	return mix(original,flat_sky,(.78-.43*night)*(1.0-smoothstep(119.0,260.0,dist)));
#endif
	vec3 r = ray / max(.41, length(ray.xz));
	// The first elevation above the ray occludes the skyline. A footprint inside
	// a shadow reads cooler, and vertical floor bands bend in perspective.
	vec3 b = p + r * 19.0;
	vec3 c = p + r * 47.0;
	vec3 d = p + r * 79.0;
	vec4 m0 = hb_at(b.xz);
	vec4 m1 = hb_at(c.xz);
	vec4 m2 = hb_at(d.xz);
	vec3 gap = vec3(m0.r, m1.r, m2.r) * 255.0 - vec3(b.y,c.y,d.y) - 12.0;
	vec3 hits = smoothstep(vec3(-1.8),vec3(1.8),gap);
	float a = max(hits.x,max(hits.y,hits.z));
	vec4 m = mix(mix(m2,m1,hits.y),m0,hits.x);
	vec3 q = mix(mix(d,c,hits.y),b,hits.x);
	float line = abs(fract((q.y - m.r*255.0 + 12.0)*.267) - .5);
	float pane = smoothstep(.21,.41,line);
	float band = smoothstep(.32,.486,abs(fract((q.x + q.z)*.30)-.5));
	// SCN-12：玻璃白天映成天蓝，对面楼只比天深一档；夜里的系数压低，夜景玻璃和原来一样暗。
	float bright = (.95 + .10*pane + .05*band - .12*m.g);
	vec3 opposite = mix(vec3(.57,.74,.89),vec3(.66,.81,.93),smoothstep(-.10,.32,ray.y))*bright;
	vec3 daylight = mix(vec3(.72,.89,.99),vec3(.36,.65,.93),smoothstep(-.025,.68,ray.y));
	float edge = .13*fres;
	vec3 sky = mix(daylight,opposite,a) + vec3(.82,.93,1.)*edge;
	sky = mix(sky,sky*vec3(.135,.185,.285) + m.b*vec3(.21,.125,.06) + m.a*vec3(.035,.09,.161),night);
	return mix(original,sky,(.78-.43*night)*(1.0-smoothstep(119.0,260.0,dist)));
}

void hb_wall(inout vec3 albedo, inout vec3 emission, vec3 p, vec3 n, float v, float night) {
	if (hb_center_on < .5) { return; }
	vec4 light = hb_at(p.xz + n.xz*2.1);
	float lower = 1.-smoothstep(3.,28.,v);
	float ao = light.g * lower;
	albedo *= vec3(1.) - vec3(.20,.16,.10)*ao;
	vec3 facade_spill = light.b * vec3(1.,.515,.196) + light.a * vec3(.166,.483,1.);
	emission += albedo * facade_spill * (.013+.145*night) * (1.-smoothstep(0.,8.,v));
}

void hb_roof(inout vec3 albedo, vec3 p) {
	if (hb_center_on < .5) { return; }
	float ao = hb_at(p.xz).g;
	vec2 cells = p.xz * vec2(.159,.304);
	vec2 aa = max(fwidth(cells),vec2(.0001));
	vec2 joint = 1.-smoothstep(vec2(.003),aa+.009,abs(fract(cells)-.5));
	float grout = max(joint.x,joint.y) * (1.-smoothstep(.08,.31,max(aa.x,aa.y)));
	float patch = fract(dot(floor(cells),vec2(.2432,.7732)));
	albedo *= (vec3(.985,.998,1.01) - vec3(.30,.27,.22)*ao)*(.982+.012*patch-.05*grout);
}

// Cool roof membranes, zinc runoffs and warmer concrete. Keep the hue stable
// for every face of a building, including those exposed after a collapse.
void hb_membrane(inout vec3 a,float seed,vec2 metre) {
	if(hb_center_on<.5){return;}
	float kind=fract(seed*91.42807+.056);
	vec3 roll=kind<.174 ? vec3(.86,.93,1.) : (kind<.335 ? vec3(.88,.965,.96) :
		(kind<.52 ? vec3(1.,.94,.885) : (kind<.73 ? vec3(.93,.95,.97) : vec3(1.,.985,.95))));
	vec2 uv=kind<.485 ? metre.xy : metre.yx;
	vec2 p=uv*vec2(.1195,.042)+seed*53.615;
	vec2 w=max(fwidth(p),vec2(.001));
	vec2 f=abs(fract(p)-.5);
	vec2 bands=1.-smoothstep(max(vec2(.0),vec2(.019,.011)-w*.52),vec2(.019,.011)+w*.56,f);
	float variation=fract(dot(floor(p),vec2(.1752,.3941)))-.5;
	float fade=1.-smoothstep(.22,.82,max(w.x,w.y));
	a*=roll*(1.+fade*(.025*variation-.05*bands.x-.04*bands.y));
}
