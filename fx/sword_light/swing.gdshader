shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "noise.gdshaderinc"

uniform int style : hint_range(0,7) = 0;
uniform vec4 beat; // head station, decay, afterglow, attack
uniform float seed;
uniform int gesture = 0;
uniform float age;
uniform float power=1.;
uniform bool clipped=false;
uniform bool echo=false;
uniform float side=1.;
uniform float thickness=1.;
varying vec3 local_pos;

void vertex(){
    // A wider outside flank is reserved for sparks and the burning feather tips.
    if (style==5) {
        // The pointed aurora takes a tighter path than the squared cuts.
        if(gesture==0){VERTEX.xy*=vec2(1.077,1.02); VERTEX.y+=.155;}
        else if(gesture==1){VERTEX.xy*=vec2(1.075,1.); VERTEX.xy+=vec2(-.07,.196);}
        else if(gesture==2 || gesture==6){VERTEX.xy*=vec2(.978,1.); VERTEX.xy+=vec2(-.077,-.112);}
        else if(gesture==3 || gesture==8){VERTEX.xy*=vec2(.949,.94); VERTEX.xy+=vec2(-.067,.042);}
        else if(gesture==4 || gesture==5){VERTEX.xy*=vec2(.78,.89); VERTEX.x-=.135;}
        else if(gesture==7){VERTEX.xy*=vec2(.94,.92); VERTEX.xy+=vec2(-.074,.075);}
        else{VERTEX.xy*=vec2(.831,.849); VERTEX.xy+=vec2(-.143,-.133);}
    }
    if (style==7) {
        VERTEX.xy*=vec2(.981,1.01);
        if(gesture==0){VERTEX.x=VERTEX.x*.965-.207; VERTEX.y-=.004;}
        if(gesture==1){VERTEX.x-=.172; VERTEX.y-=.009;}
        if(gesture==2 || gesture==6){VERTEX.xy+=vec2(-.018,-.133);}
        if(gesture==4){VERTEX.y-=.19;}
        if(gesture==5){VERTEX.x-=.087; VERTEX.y-=.047;}
        if(gesture==7){VERTEX.y-=.198;}
        if(gesture==8){VERTEX.x-=.109; VERTEX.y+=.057;}
    }
    float s=UV.x/max(.02,beat.x);
    // Shift along the guard vector, keeping the motion in the same plane.
    if (style==5) {
        float travel=.0;
        if(gesture==0){travel=-.095; VERTEX.y-=.067;}
        if(gesture==1){travel=mix(.231,-.175,smoothstep(.45,.88,s)); VERTEX.x-=.194; VERTEX.y-=.092;}
        if(gesture==2 || gesture==6) travel=.253;
        if(gesture==3) travel=.382;
        if(gesture==4) travel=mix(-.128,.31,smoothstep(.38,.9,s));
        if(gesture==5) travel=-.017;
        if(gesture==7) travel=.114;
        if(gesture==8) travel=.21;
        if(gesture==9) {travel=.102; VERTEX.x-=.05;}
        VERTEX.xy+=UV2*(travel-.064*beat.y);
    }
    if (style==7) {
        float travel=.095;
        if(gesture==0) travel=.142;
        if(gesture==1) travel=.073;
        if(gesture==2 || gesture==6) travel=mix(.01,.265,smoothstep(.38,.603,s));
        if(gesture==3) travel=.42;
        if(gesture==4) travel=mix(-.224,.31,smoothstep(.53,.98,s));
        if(gesture==5) travel=.31;
        if(gesture==7) travel=mix(.13,.31,smoothstep(.52,.81,s));
        if(gesture==8) travel=.235;
        if(gesture==9) {travel=.16; VERTEX.y-=.123;}
        VERTEX.xy+=UV2*(travel-.09*beat.y);
    }
    VERTEX.x *= side;
    if(echo) {
        VERTEX.y=-3.375-VERTEX.y*1.03;
        VERTEX.z-=.27;
    }
    local_pos=VERTEX;
}

float jag(float q, float key){
    float x=floor(q);
    return mix(h2(vec2(x,key)),h2(vec2(x+1.,key)),fract(q))-.5;
}
float fibre(vec2 p) {
    return .69*n2(p)+.31*n2(p*vec2(1.7,3.7)+17.5);
}
float net(vec2 p){
    vec2 fw=fwidth(p);
    float aa=clamp(max(fw.x,fw.y)*.45,.018,.4);
    p.x+=.5*mod(floor(p.y),2.);
    return (1.-smoothstep(.155-aa,.155+aa,length(fract(p)-.5)))*(1.-smoothstep(.48,1.61,max(fw.x,fw.y)));
}
float filament(float u,float v,float key,float width){
    float shift=age*.036;
    float x=u+.014*age;
    float z=jag(x*13.5,key)+.34*jag(x*41.-shift,key)+.18*jag(x*97.+shift,key+8.);
    float d=abs(v-z);
    float px=clamp(fwidth(d)*.7,.008,.091);
    return (1.-smoothstep(max(.0,width-px),width+px,d))*min(1.,width*2./px)+.19*exp2(-sq(d*12.));
}
void fragment() {
    float h=max(.003,beat.x);
    float past=beat.y;
    float exposure=beat.z;
    float strike=beat.w;
    float u=clamp(UV.x/h,0.,1.71);
    float v=(UV.y-.06)/thickness+.06;
    float clip_mask=1.;
    if (clipped) {
        clip_mask=step(abs(local_pos.x),2.39997)*step(abs(local_pos.y),2.69997);
    }
    float adv=UV.x-.027*age+seed;
    float large=fibre(vec2(adv*4.2,v*9.8));
    float warp=.29*sin(adv*8.+seed)+.46*(n2(vec2(adv*2.71,seed))-.5);
    float thin=fibre(vec2(adv*6.9,v*19.+warp*2.8));
    float swipe=fibre(vec2(adv*5.8,v*4.76+warp));
    float tear=smoothstep(.40,.57,swipe+.19*(thin-.5));
    float cut=large*.74+thin*.26;
    float inner=.946+.082*tear+.19*(cut-.5)-.13*(1.-tear)*smoothstep(.12,.58,1.-u);
    float back=clamp(past*1.26+.032,0.,1.12);
    float p=u-back;
    float aa=clamp(.53*fwidth(u),.0009,.018);
    float av=clamp(.51*fwidth(v),.003,.049);
    float top=1.-smoothstep(1.-aa,1.+aa,u);
    float shaft=pulse(-av,av,inner-av,inner+av,v);
    float base=smoothstep(.002,.325,u);
    float flame=smoothstep(-.117,.08,p+.124*(cut-.5));
    float width=clamp(1.14-1.11*smoothstep(.25,.854,past)*(1.43-.47*u),.023,1.13);
    float erode=1.-smoothstep(width-.042,width+.016,v+.14*(.57-cut));
    float shape=shaft*top*erode*base*flame;
    float heat=u-.78*past-(1.-strike)*.285;
    if(gesture==2 || gesture==6 || gesture==9) heat-=.048;
    float dark=clamp(heat-.19*v,0.,1.);
    float grazing=1.-smoothstep(.0,.185,v);
    float edge=line(v-.013,.013);
    float scratch=smoothstep(.51,.72,cut);
    float crest=heat+.131*grazing-.323*v+.146*(swipe-.5);
    
    float taper=smoothstep(.05,.31,u);
    vec3 rgb=vec3(0.);
    float plus=0.;
    vec3 arc=vec3(0.);
    
    if (style==0) {
        // Amber. An opaque white edge with a darker torn foil on the hollow side.
        vec3 ember=mix(vec3(.128,.025,.008),vec3(.962,.242,.018),smoothstep(-.08,.41,dark));
        rgb=mix(ember,vec3(1.53,.91,.147),smoothstep(.195,.62,crest));
        rgb=mix(rgb,vec3(2.34,1.89,1.31),smoothstep(.398,.832,crest+.079*tear-.21*past));
        rgb*=.919+.087*thin+.09*scratch-.39*(1.-tear)*smoothstep(.47,.85,v);
        rgb+=vec3(.54,.32,.089)*grazing*taper+vec3(.18,.055,.007)*edge;
        float ridge=line(v-(.16+.04*large+.065*u),.020);
        rgb+=vec3(.83,.47,.058)*ridge*smoothstep(.20,.41,cut);
        shape*=mix(.33,1.,smoothstep(.064,.468,heat));
    } else if(style==1) {
        // A violet core with a cold, nearly cyan cutting face.
        vec3 ink=mix(vec3(.009,.005,.042),vec3(.032,.001,.58),smoothstep(.13,.64,heat));
        rgb=mix(ink,vec3(.328,.19,1.08),smoothstep(.023,.65,crest+.093-.33*v+.22*(tear-.5)));
        rgb=mix(rgb,vec3(.34,.86,1.42),smoothstep(.451,.70,crest+.117*tear));
        rgb=mix(rgb,vec3(1.96,1.52,2.86),smoothstep(.559,.812,crest+.006));
        float gouge=smoothstep(.56,.85,cut)*smoothstep(.41,.86,v)*(1.-smoothstep(.58,.94,heat));
        rgb=mix(rgb,ink,gouge);
        rgb+=vec3(.41,.59,1.02)*(edge+line(v-.065-.06*large,.016)*scratch);
        rgb+=vec3(.17,.28,.36)*line(v-.58-.16*(large-.5),.034)*smoothstep(.33,.69,thin);
    } else if (style==2) {
        vec3 clear=mix(vec3(.004,.109,.047),vec3(.045,1.10,.48),smoothstep(.07,.59,heat));
        rgb=mix(clear,vec3(.73,1.15,.45),smoothstep(.321,.801,heat-.046*v+.08*grazing));
        rgb=mix(rgb,vec3(1.09,1.45,.91),smoothstep(.63,1.018,crest+.043));
        rgb+=vec3(.53,.69,.51)*edge;
        rgb+=vec3(.21,.48,.17)*net(vec2(UV.x*125.,v*17.));
        float stripe=line(v-.57-.065*sin(u*9.)-.05*large,.076);
        rgb+=vec3(.32,.36,.17)*stripe*smoothstep(.34,.52,u);
        shape*=.47+.53*smoothstep(.13,.69,u);
    } else if (style==3) {
        // Fire has a brush-shaped end rather than the straight cap of the first three.
        float sparks=fibre(vec2(adv*6.1,v*5.3+warp*2.+large*.56));
        float e=v+.029*sin(18.*adv)+.241*(sparks-.5)+.054*(thin-.5)-.027;
        float teeth=.096*sin(v*20.+seed*13.)+.039*sin(v*42.)+.252*(sparks-.52)+.136*(thin-.49);
        float lobe=1.002-.150*sq(e-.37)+teeth+.086*(cut-.5)-.032*past;
        float brush=1.-smoothstep(lobe-.039,lobe+.028,u);
        float foil=1.-smoothstep(.47,.81,abs(e-.33)+.47*(.53-sparks)+.15*(.55-thin));
        float wisps=smoothstep(.37,.71,sparks+.14*thin);
        float spread=abs(e-.33)*1.28+.55*(1.-wisps);
        float core=1.-smoothstep(.063,.402,abs(e-.337)+.23*(.47-sparks));
        float burning=smoothstep(.15,.69,heat+.17*wisps);
        rgb=mix(vec3(.21,.009,.019),vec3(1.053,.043,.025),burning);
        rgb=mix(rgb,vec3(2.14,.897,.037),core*burning);
        rgb=mix(rgb,vec3(3.62,2.81,1.52),smoothstep(.53,.94,core)*smoothstep(.31,.751,heat));
        rgb+=vec3(.77,.55,.086)*line(e-.01,.026)*burning;
        rgb+=vec3(.68,.21,.01)*smoothstep(.57,.81,sparks)*smoothstep(.27,.47,heat);
        float strands=smoothstep(.43,.63,cut+.162*thin);
        float soft=1.-smoothstep(.77,1.03,spread);
        shape=brush*flame*base*max(foil*(.14+.86*max(soft,strands)),core)*smoothstep(-.23,.18,heat);
        shape*=1.-smoothstep(.10,.48,abs(e-.35)*past);
        shape*=smoothstep(-.12,.32,p+swipe*.16-.15)*mix(.32,1.,smoothstep(.07,.48,heat));
        float comb=1.-smoothstep(1.087,1.16,u+.059*sin(v*21.+seed+2.*large)+.218*(.49-thin));
        float singe=comb*base*flame*smoothstep(.35,.66,sparks+.16*large)*smoothstep(.55,.89,heat);
        shape=max(shape*max(core,.37+.63*tear),singe*.34);
        rgb+=vec3(.74,.18,.027)*singe;
        rgb=mix(vec3(.934,.089,.026),rgb,1.-.32*tear*(1.-core));
        float weak=1.-smoothstep(.935,1.076,u+.08*(1.-sparks));
        rgb=mix(vec3(.69,.056,.065),rgb,weak);
        shape*=smoothstep(-.67,-.45,v)*(1.-smoothstep(1.24,1.50,v));
    } else if(style==4) {
        vec3 night=mix(vec3(.013,.008,.091),vec3(.22,.013,.84),smoothstep(.067,.56,dark));
        float band=.47+.49*sin(v*7.4+u*3.3-2.9+swipe*.76);
        vec3 mesh=mix(vec3(.020,.082,1.24),vec3(.776,.009,1.06),band);
        rgb=mix(night,mesh,smoothstep(.025,.44,heat+.09-.42*v));
        rgb+=vec3(.39,.49,.36)*net(vec2(UV.x*111.,v*12.8))*smoothstep(.0,.3,heat);
        rgb=mix(rgb,vec3(.27,1.07,1.73),smoothstep(.51,.74,crest+.05-.29*v));
        rgb=mix(rgb,vec3(2.43,1.71,2.45),smoothstep(.569,.817,heat+.075-.393*v-.064*large));
        rgb+=vec3(.61,.46,.76)*edge;
        rgb+=vec3(.39,.49,.46)*line(v-.27-.056*sin(6.*u),.018);
    } else if(style==5) {
        // Opposing points; the outside colour changes from violet to pool blue.
        float z=clamp(u,0.,1.);
        float kite=pow(max(0.,sin(z*PI)),.963);
        float dist=abs(v-.185-.278*kite);
        float w=kite*.568*(1.-.326*past);
        shape=top*base*(1.-smoothstep(w-.018,w+.023,dist+.22*(.49-cut)*kite));
        shape*=1.-smoothstep(-.31,.061,past*1.33-u);
        float patina=smoothstep(.03,.27,v+.085*(.53-thin)-.29*u);
        vec3 glass=mix(vec3(.37,.076,.94),vec3(.715,.082,1.06),smoothstep(.06,.48,heat));
        rgb=mix(vec3(.031,.017,.164),glass,smoothstep(.13,.38,u-.12*v));
        float cyan=1.-smoothstep(.058,.251,v+.405-.914*u+.36*(.51-swipe));
        rgb=mix(rgb,vec3(.052,.77,1.58),cyan);
        rgb=mix(rgb,vec3(1.28,1.37,2.61),smoothstep(.45,.754,heat-v*.46+.041*large)*cyan*(1.-smoothstep(.666,.982,u)));
        rgb*=1.-.69*patina*smoothstep(.32,.78,v)*swipe;
        rgb=mix(rgb,vec3(.039,.001,.18),smoothstep(.049,.37,v-.31*u)*.61*(1.-tear));
        rgb*=1.-smoothstep(.16,.43,past)*.21;
        rgb=mix(rgb,vec3(.035,.0,.156),smoothstep(.51,.86,v-.24*(1.-swipe))*.73);
        rgb+=vec3(.115,.0,.57)*smoothstep(.473,.63,swipe)*smoothstep(.29,.51,u);
        shape*=1.-smoothstep(.228,.645,past)*.97;
    } else if(style==6) {
        float bevel=.583+.094*(large-.50)-.081*smoothstep(.46,.55,u);
        float darkside=smoothstep(bevel-.016,bevel+.018,v+.22*(.38-cut));
        float chip=step(.53,thin)*step(.39,large)*step(.58,v);
        rgb=mix(vec3(.081,.036,.32),vec3(.45,.61,1.34),smoothstep(-.064,.337,heat));
        rgb=mix(rgb,vec3(1.48,1.46,2.21),smoothstep(.353,.761,crest-.09*v));
        rgb=mix(rgb,mix(vec3(.019,.005,.095),vec3(.146,.015,.633),smoothstep(.19,.70,u)),min(1.,darkside*(1.-smoothstep(.674,1.10,heat))+.194*chip));
        rgb+=vec3(.28,.38,.52)*line(v-.47+.17*cut,.018)*smoothstep(.45,.66,thin);
        rgb+=vec3(.51,.12,.98)*edge;
        shape*=1.-.47*darkside*(1.-smoothstep(.02,.41,heat));
        shape*=1.-.55*smoothstep(.17,.68,past)*(1.-smoothstep(.29,.85,u));
    } else {
        float cap=1.067-.142*sq(v-.27)+.138*(swipe-.51)+.024*sin(v*24.+seed)+.052*(thin-.52);
        float contour=v-.057*sin(u*4.2)+.035;
        float tail=pulse(-.16,.03,.903,1.042,contour+.059*(.6-swipe));
        shape=smoothstep(.028,.194,u+.225*(swipe-.51))*smoothstep(-.22,.17,p-.15*past)*tail*(1.-smoothstep(cap-.024,cap+.013,u))*mix(.81,1.,erode);
        shape*=1.-smoothstep(.62,.97,past);
        float hair=line(contour+.016,.014)*smoothstep(.07,.45,u)*(1.-smoothstep(.74,1.,u));
        float slash=line(contour-.145,.061)+line(contour-.291,.016);
        vec3 plum=mix(vec3(.007,.001,.093),vec3(.043,.003,.42),smoothstep(.53,.92,heat+.22*past));
        rgb=mix(plum,vec3(.72,.121,1.47),smoothstep(.74,.978,heat+.51*past-.158*v+.066*swipe));
        rgb+=vec3(3.98,3.11,4.8)*smoothstep(.251,.729,heat+.314*past)*(slash+hair);
        rgb+=vec3(1.26,.77,1.75)*smoothstep(.856,1.016,heat+.55*past-.149*v)*(.39+.64*swipe);
        rgb=mix(rgb,vec3(.025,.006,.383),smoothstep(.951,1.067,u-.096*(swipe-.32))*.93);
        rgb+=vec3(.061,.012,.385)*pow(max(u,0.),2.)*smoothstep(.34,.78,swipe);
        rgb+=vec3(.55,.34,1.17)*line(contour-.246,.017)*smoothstep(.32,.64,u);
        shape=max(shape,hair*flame*.37);
        shape*=.74+.26*smoothstep(.061,.69,u);
    }
    // The smoke retains the original track while its incandescent leading edge runs out.
    if(style!=6 && style!=7){
        float fast=(gesture==3 || gesture==8)?.34:.56;
        float sink=mix(.007,fast,smoothstep(.024,.475,past));
        if(style==5) sink*=.37;
        if(style==0) sink*=.54;
        shape*=1.-sink*smoothstep(.011,.86,v);
        shape*=1.-smoothstep(.35,.86,past)*.22;
        shape*=mix(.64,1.,smoothstep(.08,.64,u));
    }
    float smoke=top*base*(.017+.11*tear+.079*grazing+.13*smoothstep(.48,.76,thin))*shaft*smoothstep(.05,.31,past);
    smoke*=1.-smoothstep(.44,.96,past);
    if(style==7) smoke*=.06;
    if(style==3 || style==5) smoke*=.71*.87*(1.-smoothstep(.74,.98,u));
    vec3 grey=vec3(.204,.219,.26)*(.74+.43*large);
    float mix_weight=clamp(shape,0.,1.);
    float alpha=mix_weight+smoke*(1.-mix_weight);
    vec3 result=mix(grey,rgb,mix_weight/max(alpha,.0001));
    if(style==1 || style==2 || style==4) {
        float gate=top*smoothstep(.055,.29,u)*(.7+.3*thin);
        float cable=.171+.213*sin(u*8.+seed)+.35*past;
        float zig=filament(adv+.017*age,(v-cable)*1.28,seed+.8,.018);
        float fork=filament(adv+.018*age,(v-.62)*1.49,seed+2.2,.019);
        float hot=max(.02,smoothstep(.29,.57,large+.24*thin));
        float path=zig+.86*fork*smoothstep(.12,.59,past);
        float incidence=(1.-smoothstep(.366,.713,abs(v-.32)))*(1.-smoothstep(.59,.992,u)*(1.-past));
        plus=path*incidence*gate*(.18+.71*hot)*(1.-smoothstep(.58,.94,past));
        if(style==1) arc=vec3(1.17,1.37,4.22);
        if(style==2) {arc=vec3(2.65,3.58,.184); plus*=smoothstep(.47,.67,large+.19*thin);}
        if(style==4) {arc=vec3(2.73,1.76,.178); plus*=smoothstep(.29,.71,large+.19*thin);}
    }
    vec3 aura=vec3(.87,.43,.056);
    if(style==1 || style==6) aura=vec3(.251,.014,.98);
    if(style==2) aura=vec3(.044,.61,.242);
    if(style==3) aura=vec3(.95,.092,.018);
    if(style==4 || style==7) aura=vec3(.407,.037,.79);
    if(style==5) aura=vec3(.119,.0,1.55);
    float ext=max(max(v-.89,-v),0.);
    float bleed=exp2(-sq(ext*4.6)-sq(max(u-1.,0.)*20.))*smoothstep(.12,.8,heat)*base*flame;
    if(style==5) bleed*=smoothstep(.0,.225,1.-u)*(1.-smoothstep(.106,.58,past))*exp2(-sq((v-.48)*1.81));
    if(style==3) bleed*=.46;
    if(style==7) bleed*=.176;
    if(style==1 || style==4) bleed*=.72;
    vec3 premul=result*alpha+arc*plus+aura*bleed*.145;
    alpha=clamp(alpha+.08*bleed,.0,1.);
    alpha=clamp(alpha+plus*.41,.0,1.);
    vec3 color=premul/max(.001,alpha);
    if(echo){
        color=min(color,vec3(1.6));
        alpha*=.245*smoothstep(1.49,2.09,-local_pos.y)*(1.-smoothstep(2.12,2.94,-local_pos.y));
    }
    ALBEDO=max(color,vec3(.0))*power;
    ALPHA=clamp(alpha*exposure*clip_mask,0.,1.);
}
