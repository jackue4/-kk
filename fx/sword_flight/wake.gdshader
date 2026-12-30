shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
#include "common.gdshaderinc"

// 游戏里剑气走直线、匀速：尾迹的位置和转角都能直接算出来，不用每帧传 25 组历史点。
// 节点原点在剑尖，身后是 +X。tail_len 是尾迹有几个半径长，tail_phase 是这一段占全程的几成。
uniform float tail_len=2.4;
uniform float tail_phase=.2;
uniform float turn_k=.5;
uniform float tail_fill=1.;
varying flat float lane;
varying vec3 strip;
float heading(int id,float p){
    if(id==0)return .252*(1.-p)-.063;
    if(id==1)return -.32*sin(p*TAU+.43);
    if(id==2)return .36-.69*p;
    if(id==3)return -.24+.35*p;
    if(id==4)return .11*sin(p*TAU);
    if(id==5)return -.67+.93*smoothstep(.03,.774,p);
    if(id==6)return .14*sin(p*PI);
    return -.34+.41*smoothstep(.19,.69,p);
}
void vertex(){
    float k=UV2.x;
    lane=k;
    float u=UV.x;
    float v=2.*UV.y-1.;
    float back=clamp(phase-u*tail_phase,0.,1.);
    vec4 knot=vec4(u*tail_len,0.,0.,1.);
    vec2 turn=vec2(heading(style,back)*turn_k,back);
    float t=turn.y;
    float width=knot.w;
    float wing=k<1.5?1.:-1.;
    float twist=turn.x;
    float outwards=sin(PI*u);
    float y=v;
    float z=.15*sin(y*2.1+u*4.+seed);
    float bow=.914;
    float offset=.07;
    if(k>.5) {
        float arc=(.24+.47*abs(sin(2.32*t+u*1.14)));
        y=v*.398+wing*arc*(.76+.21*outwards);
        z=wing*(.24+.322*outwards);
    }
    if(style==1){
        bow=.93;
        y+=wing*.115*sin(14.*u+age*17.+k)*outwards;
    }else if(style==2){
        if(k>.5){
            y=wing*(.352+.53*sin(PI*t))+.409*v;
            z=wing*(.111+.368*sin(t*PI)+.07*outwards);
        }else y*=.74;
        bow=.646;
    }else if(style==3){
        y+=.28*u+.074*sin(u*9.-age*6.+k)*outwards;
        z+=.27*outwards*sin(v*9.+age*6.);
    }else if(style==4){
        float p=(k==2.?1.:-1.);
        y=(k<.5?.63*v:v*.39+p*(.32+.24*sin(6.2*t)));
        z=p*.33*sin(PI*t)+.36*y*p;
        offset=.0;
        if(k>.5)offset-=.35*y*p;
    }else if(style==5) {
        float wavy=sin(u*6.+age*4.);
        y=(k<.5?v*.82:wing*.49+.32*v)-.33*(wavy+.42)*outwards;
        z+=.31*sin(PI*t+u*5.)*outwards;
        bow=.68;
    }else if(style==6){
        bow=1.08;
        if(k>.5)y=.31*v+wing*(.5+.29*u);
    }else if(style==7){
        if(k>.5)y=.314*v+wing*(.68-.42*pow(u,.4));
    }
    float rolloff=smoothstep(.015,.97,u);
    float spent=style==3?.475:(style==5?.29:.58);
    if(style!=2) {y*=1.-spent*rolloff; z*=1.-.32*rolloff;}
    if(style==0 && k>.5){y*=.825; y+=.074*wing*sin(u*6.+t*3.);}
    if(style==2 && k<.5)y*=.792;
    if(style==3) y+=.13*outwards*sin(8.*u+k+.36*v);
    if(style==5 && k>.5)y+=.16*wing*sin(u*7.+t*3.);
    vec2 yz=rot(vec2(y,z),twist);
    float front=style==6?abs(y):1.-sqrt(max(.0,1.-y*y));
    vec3 shape=vec3(bow*front+offset+.21*u,yz);
    if(style==5)shape.x+=.168*y;
    VERTEX=knot.xyz+width*shape;
    strip=vec3(u,v,t);
}
void fragment(){
    float u=strip.x;
    float v=strip.y;
    float t=strip.z;
    float k=lane;
    float sv=abs(v);
    float j=seed+k*7.32;
    float x=u*4.-age*3.91;
    float noise=fb(vec2(x*.66+j,v*4.38+t*2.4));
    float y=v+.26*(noise-.5)*(.36+u*1.6);
    float webs=fb(vec2(x*1.05+j,y*17.+noise*2.5));
    float cells=fb(vec2(u*6.48-age*5.+j,y*4.6-.73*age));
    float threads=n2(vec2(u*7.+j-age*6.,v*69.+webs*3.2));
    float speedline=smoothstep(.37,.76,webs+.235*threads);
    float bound=1.-smoothstep(.59,.994,u+.42*(.49-noise)+.089*sv);
    float wisp=smoothstep(.25,.67,cells+.44*(webs-.5)-.36*u);
    float fibers=.095+.56*speedline+1.33*smoothstep(.618,.884,threads+.19*webs);
    float volume=(1.-smoothstep(.38,1.,sv+.217*(.42-noise)))*(.49+fibers*.439);
    float sheet=volume*(.054+.45*wisp+.194*speedline);
    float lands=1.-smoothstep(.61,.997,sv);
    float front=smoothstep(.0,.117,u);
    float root=(1.-smoothstep(.02,.58,u));
    vec3 rgb=pigment*sheet;
    float flag=k<.5?1.:.49;
    float spine=bell(y*37.);
    float tip=bell(u*2.4);
    float flick=.58+.42*webs;
    if(style==0) {
        float wire=laser(v-.024,.009)+.44*laser(v+.285+.13*noise,.013);
        rgb=mix(base_tone,pigment,.28+webs)*sheet*(.44+root);
        rgb+=accent*(wire*.47*speedline+.053*volume*threads+spine*.14);
        rgb+=vec3(1.07,.375,.026)*bell(v*7.)*.15;
    }else if(style==1 || style==2) {
        vec3 core=style==1?vec3(.514,.786,2.1):vec3(1.08,1.41,.207);
        float jump=floor(age*18.);
        float main_wire=y-(.61-.16*u)*bolt(u*1.29,j+jump)-.26*sin(k*6.+t*8.4);
        float other=y-.73*bolt(u,j+1.+jump)+.252*cos(u*7.+k+phase*.7);
        float path=laser(main_wire,.013)+.20*bell(main_wire*17.);
        path+=.78*(laser(other,.008)+.116*bell(other*21.))*smoothstep(.39,.77,cells+.27*threads);
        if(style==2){
            path*=smoothstep(.28,.61,webs+.096*flick);
            if(k<.5)path*=.36;
            else flag=.864;
        }
        rgb=mix(base_tone,pigment,.43+webs*.56)*sheet*.83;
        rgb+=core*path*mix(.67,1.57,front)*(.59+.47*root);
        rgb+=accent*.149*spine*speedline;
    }else if(style==3) {
        float burst=fb(vec2(x*1.47,3.3*y-1.7*age+noise*2.31));
        float glow=smoothstep(.33,.76,burst+.21*webs-.17*u)*(.42+.51*speedline);
        float whip=smoothstep(.42,.86,1.17*glow-.16*sv+.28*speedline+.23*threads);
        rgb=vec3(.939,.042,.005)*volume*(.22+.81*wisp+1.37*glow);
        rgb+=vec3(1.46,.288,.004)*whip*bell(sv*1.96)*(.43+root);
        rgb+=vec3(.993,.65,.079)*whip*whip*root*speedline;
        if(k>.5)flag=.667;
    }else if(style==4){
        float cols=step(.397,h2(vec2(floor(u*9.2-age*24.),floor(v*27.)+j)));
        float scan=laser(fract((v+.012)*9.+.14*sin(u*10.))-.5,.029);
        vec3 club=k==2.?pigment:(k==1.?accent:vec3(.38,.039,1.));
        rgb=club*((.16+.63*cols)*sheet+.777*scan*cols*speedline+.116*volume);
        rgb+=club*dot_grid(vec2(u*96.-age*31.,v*22.),.23)*.26*detail*volume;
        rgb+=mix(accent,pigment,smoothstep(.04,.811,u))*laser(v+.052,.018)*volume;
        if(k>.5)flag=.93;
    }else if(style==5) {
        vec3 tint=mix(vec3(.04,.636,1.),vec3(.544,.024,1.22),smoothstep(-.18,.95,y+u*.51+.27*(noise-.5)));
        float silk=bell((v+.42*sin(4.*u+phase*3.)+.21*(webs-.5))*9.);
        float fine=laser(v+.28*cos(u*4.+phase*2.),.012);
        rgb=tint*(.72*sheet+.163*silk+.397*fine*speedline+.172*volume);
        rgb+=accent*bell(y*24.)*.17;
    }else if(style==6) {
        float shaft=laser(v-.14,.016)+laser(v+.08,.035)*.68;
        float blade=1.-smoothstep(.083,.11,abs(v+.165*u-.19));
        rgb=pigment*sheet*.43+accent*(shaft*speedline*.98+.229*blade*volume*speedline);
        rgb+=vec3(.138,.056,.87)*bell(v*6.)*.26;
        if(k>.5)flag=.773;
    }else{
        float beam=laser(v+.018,.014)+.43*laser(v+.114,.012);
        vec3 hue=mix(pigment,accent,.24+.68*root);
        rgb=hue*beam*mix(.57,1.06,front)+vec3(.166,.006,.57)*sheet*.64;
        rgb+=pigment*bell(v*12.)*.271;
        flag=k<.5?.77:.754;
    }
    float retreat=1.-smoothstep(.14,.94,fade*1.17+.22*u+.412*(.46-cells));
    float taper=lands*bound*(1.-smoothstep(.69,.995,u))*smoothstep(.0,.072,u);
    float hole=fb(vec2(u*4.61+j-3.5*age,v*3.78+t*.72+noise));
    float patches=smoothstep(.24,.61,hole+.24*(webs-.44)+.087*root-.16*u);
    float comb=smoothstep(.0,.397,1.-u-.344*sv-.151*(1.-webs));
    taper*=comb*mix(.12,1.,patches);
    if(style==1 || style==2)taper=mix(taper,lands*bound*comb*smoothstep(.0,.045,u),.39);
    if(style==0) taper*=.676+.36*root;
    if(style==2 && k<.5)taper*=.32;
    if(style==3) taper*=.773;
    if(style==5) taper*=.77;
    if(style==7) taper*=1.03;
    ALBEDO=max(vec3(.0),rgb)*energy*flag*tail_fill*taper*retreat*(.29+.86*tip);
    ALPHA=1.;
}
