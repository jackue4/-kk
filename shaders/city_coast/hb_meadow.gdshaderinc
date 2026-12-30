// 浜町两处海滨花园，和 meadow.py 使用相同的米坐标、分岔点与种植退距。
// x 为主路的边缘距离，y 为分路和外圈的边缘距离，z 为种植带外沿。
float winds_path(vec2 p) {
	float d=-p.x-937.;
	return abs(p.y-(1033.-.204*d-5.41*sin(d*.059)));
}

float meadow_round(vec2 corner,float radius){
    return min(max(corner.x,corner.y),0.)+length(max(corner,vec2(0.)))-radius;
}

vec3 meadow_paths(vec2 p) {
    vec2 q=vec2(abs(p.x),p.y)-vec2(835.,1024.);
    bool blue=p.x>.0;
    float lane=blue ? 8.46*sin(q.x*.047)+2.316*sin(q.x*.092)
                    : 9.*clamp(1.423*sin(.069*q.x),-1.,1.);
    float link=blue ? 10.5*sin(.063*q.y) : -8.5*clamp(q.y*.106,-1.,1.);
    float loop_;
    if(blue){
        vec2 radii=vec2(87.,35.);
        float l=length(q/radii);
        loop_=(l-1.)*l/max(.001,length(q/(radii*radii)));
    }else{
        loop_=meadow_round(abs(q)-vec2(69.,17.),18.);
    }
    return vec3(abs(q.y-lane)-2.28,min(abs(q.x-link)-1.91,abs(loop_)-1.375),
                meadow_round(abs(q)-vec2(91.,34.),13.));
}

vec4 meadow_paint(vec2 p,vec3 paths,vec3 seed,float dist,float aa) {
    vec2 q=vec2(abs(p.x),p.y)-vec2(835.,1024.);
    bool blue=p.x>.0;
    float nest=min(paths.x,paths.y);
    // 大簇花色沿坡向展开，细簇受地面植被遮罩影响，不把花海画成匀宽条带。
    float phase=q.y+.238*q.x+5.96*sin(.074*q.x+.052*q.y);
    float split=.5+.5*sin(phase*.237+seed.x*2.742+seed.y*1.91);
    float dense=clamp(dot(seed,vec3(.16,.289,.665)),0.,1.);
    float accent=smoothstep(.751,.976,.514*split+.59*dense);
    vec3 hue=blue ? mix(vec3(.38,.59,.87),vec3(.64,.84,.96),split)
                  : mix(vec3(.56,.44,.78),vec3(.82,.64,.90),split);
    hue=mix(hue,blue?vec3(.94,.957,1.):vec3(.934,.825,.952),accent*.60);
    float strand=sin(phase*2.41+seed.y*1.6)*.051;
    float flower=smoothstep(.264,.753,dense+strand+.042*accent);
    float lawn=smoothstep(.714,1.926,nest+seed.g*.33);
    float plains=smoothstep(6.,47.,dist)*.199 + smoothstep(45.,139.,dist)*.334;
    float turf=clamp(.25*seed.r+.189*seed.g+.561*seed.z,0.,1.);
    vec3 low=mix(vec3(.38,.55,.28),vec3(.54,.69,.34),turf);      // SCN-12：花下的草用草坪的绿，不要黑绿
    float bloom=clamp(.834*flower+.566*plains,0.,.904);
    vec3 bed=mix(low,hue,lawn*bloom);
    bed*=.84+seed.x*.05+seed.y*.12+seed.z*.22;
    float buffer=-paths.z+(seed.g-.51)*3.684;
    float border=smoothstep(.78,5.17,buffer+seed.x*1.433);
    float cov=smoothstep(-.09-aa,1.96+aa,buffer+(seed.y-.49)*1.352);
    bed=mix(low*1.167,bed,border);
    return vec4(bed,cov);
}
