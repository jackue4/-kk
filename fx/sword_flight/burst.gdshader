shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never,shadows_disabled,fog_disabled;
#include "common.gdshaderinc"

varying flat float shard;
varying vec3 coord;
varying float alive;

void vertex(){
    float k=UV2.x;
    shard=k;
    float side=mod(k,2.)<.5?1.:-1.;
    float u=UV.x;
    float v=UV.y*2.-1.;
    float y=2.*u-1.;
    float taper=1.-abs(y);
    float delay=.009*k;
    float a=max(.0,age-delay);
    float fast=1.-pow(1.-clamp(a/.148,0.,1.),3.);
    float sweep=1.-pow(1.-clamp(a/.414,0.,1.),2.4);
    float life=1.-smoothstep(.043,.34,a);
    float reach=(.12+.91*fast)*(1.-.31*a);
    float thick=.096;
    vec3 p=vec3(0.);
    if(style==0){
        // A blade cuts through the point, then sheds a pair of pressure waves.
        if(k==0.){
            thick=.119*(1.-smoothstep(.038,.299,a));
            p.xy=rot(vec2(v*thick*(.23+taper),1.65*y*reach),-.297);
            life=1.-smoothstep(.053,.32,a);
        }else if(k<3.){
            float t=PI*(.5+y*.426);
            float r=sweep*(1.58+.144*k)+.078+v*.097*(1.-sweep);
            p=vec3(.36*cos(t),side*.266*sin(t),1.05*sin(t))*r;
            p.xy=rot(p.xy,side*.147);
            p.z+=.19*y;
            p.x-=.53*sweep;
            life=(1.-smoothstep(.092,.428,a))*.94;
        }else{
            p.xy=rot(vec2(2.32*y*reach,v*.038*(.08+taper)),.077);
            life=1.-smoothstep(.036,.14,a);
        }
    }else if(style==1){
        float b=bolt(u,seed+floor(age*22.)+k);
        float turn=(k<1.5?.556:1.326)*side+.26;
        float rnd=h2(vec2(k+seed,step(.0,y)));
        float path=y*(.93+rnd*.788)*(.068+.922*fast);
        p.xy=rot(vec2(path,v*.046+(.412+.281*rnd)*b*abs(y)),turn);
        p.z=side*sin(PI*y)*.45;
        life=(1.-smoothstep(.052,.193+.198*rnd,a))*(.72+.26*sin(a*96.+k));
    }else if(style==2){
        float angle=(.56+.384*h2(vec2(k,seed)))*side+(k>1.5?PI:0.);
        float leaf=pow(max(.0,sin(PI*u)),.64);
        float d=leaf*v*(.178-.091*sweep);
        p.xy=rot(vec2((u+.21*sweep)*(1.039+.32*h2(vec2(seed,k)))*(.04+fast),d+.266*side*leaf*sweep),angle);
        p.z=leaf*.317*side;
        life=1.-smoothstep(.062,.35+.12*h2(vec2(k,seed+.35)),a);
    }else if(style==3){
        float up=1.-pow(1.-u,1.65);
        float x=sin(u*3.34+k*.24)*(.37+.014*k)*side+.092*k*side*sweep;
        p.x=(x-.272*up)*fast+v*(.323-.295*u)*(1.-.48*sweep)+.155*up*bolt(u+age*.63,seed+k);
        p.y=-.439*fast+(1.72*up+.37*u-.216*k)*(.51*fast+.7*sweep);
        p.y+=.37*smoothstep(.06,.33,a);
        p.z=side*.235*sin(u*PI)+v*.06;
        life=(1.-smoothstep(.109,.548,a))*(1.-.074*k);
    }else if(style==4){
        float skew=side*(.68-.34*sweep);
        p.xy=rot(vec2(1.88*y*reach,(k<2.?.098:.035)*v*(.21+taper)),skew);
        if(k>1.5)p.y+=side*(.046+.38*sweep);
        p.z=side*y*.72;
        life=1.-smoothstep(.094,.36,a);
    }else if(style==5){
        float b=u*3.91-.178;
        float rad=.116+1.281*sweep+v*(.176-.11*sweep);
        p=vec3(.93*sin(b),side*.455*(1.-cos(b)),.48*sin(2.*b))*rad;
        if(k>1.5){p*=.75;p.x*=-1.;p.z*=-1.;}
        p.xy=rot(p.xy,.30);
        p.x-=.309*sweep;
        life=(1.-smoothstep(.104,.49,a))*(1.-.14*k);
    }else if(style==6){
        float b=(.28+.608*k)*side;
        float zig=jag(u*9.,k+seed)*.331;
        p.xy=rot(vec2((1.371+.077*k)*reach*y,zig*abs(y)+v*.096*taper),b);
        p.z=.433*sin(3.*y+k)*fast;
        life=1.-smoothstep(.061,.344,a);
    }else{
        float after=smoothstep(.042,.115,age);
        if(k<1.5){
            float incision=.061+.17*after;
            p.xy=rot(vec2(v*incision*(.064+taper)*(.9-.58*sweep),1.6*y*reach),-.296);
            if(k>.5)p.xy+=rot(vec2(.183*(.5+sweep),.077),-.296);
        }else{
            p.xy=rot(vec2(y*2.31*reach,.023*v),-.092+.053*side);
            p.y+=side*.217*sweep;
        }
        life=(1.-smoothstep(.062,.473,a))*(.69+.31*after);
    }
    coord=vec3(u,v,a);
    alive=life*smoothstep(delay,delay+.012,age);
    VERTEX=p;
}

void fragment(){
    float k=shard;
    float u=coord.x;
    float v=coord.y;
    float a=coord.z;
    float d=abs(v);
    float noise=fb(vec2(u*7.1+seed+k,v*3.77-a*8.));
    float st=n2(vec2(u*28.-age*9.,v*16.+k));
    float tw=sin(PI*u);
    float leaf=smoothstep(.0,.311,max(.0,tw));
    float gate=1.-smoothstep(.7,.986,d);
    float slash=1.-smoothstep(.08,.381,d);
    float extent=leaf*gate;
    vec3 hot=accent;
    vec3 col=pigment*(.73+.32*noise)+accent*(slash+.27*tw);
    if(style==0) {
        if(k<.5) {
            col=vec3(.96,.236,.018)+accent*(1.9*slash+.32*tw)+PEARL*laser(v,.065);
            extent*=smoothstep(.13,.53,noise+.63*slash-.13*age);
        }else{
            col=accent*(.66+.94*slash);
            extent*=smoothstep(.12,.41,tw+.28*noise)*(.53+.35*st);
        }
    }else if(style==1){
        col=pigment*.96+vec3(.95,1.18,2.4)*laser(v,.127)+accent*slash;
        extent*=(.13+.74*slash+.38*shock)*smoothstep(.02,.58,tw+.17*noise-a*.43);
    }else if(style==2) {
        col=mix(vec3(.016,.21,.06),pigment,smoothstep(.22,.56,noise));
        col+=accent*(.761*laser(v+.068*sin(8.*u),.064)+.417*laser(d-.71,.049)+.21*st);
        col+=vec3(.377,.477,.093)*step(.91,fract(6.*u+.381*abs(v)+.24*noise));
        extent*=(.74+.22*noise)*smoothstep(.121,.409,noise+.27*tw-.75*a);
    }else if(style==3){
        float rip=fb(vec2(v*5.13+1.82*noise,u*4.66-age*5.4+k));
        float t=.55+noise*.25-.48*u-.29*d+.371*rip;
        col=mix(vec3(.48,.019,.0),vec3(1.61,.206,.007),smoothstep(.16,.56,t));
        col=mix(col,vec3(1.72,1.168,.122),smoothstep(.536,.757,t));
        extent*=smoothstep(.22,.561,t+.126*st-a*.786)*smoothstep(.207,.58,noise+.416*st-.25*d);
    }else if(style==4){
        hot=mod(k,2.)<.5?accent:pigment;
        float scan=step(.34,h2(vec2(floor(52.*u),floor(age*21.)+k)));
        col=hot*(.87+scan*.36)+vec3(1.)*laser(v,.083);
        extent*=.61+.4*scan;
    }else if(style==5){
        col=mix(vec3(.057,.83,1.21),vec3(.77,.161,1.13),smoothstep(.162,.876,u+.12*noise));
        col+=hot*(.577*laser(v-.418,.088)+.469*slash);
        extent*=.596+.24*noise;
    }else if(style==6){
        col=mix(base_tone,accent,step(.0,v))+.192*noise+vec3(.793,.82,1.6)*laser(v,.092);
        extent*=.76+.24*st;
    }else{
        col=vec3(.012,.001,.039)+vec3(.202,.012,.513)*d*d;
        col+=accent*laser(v-.657,.096)*2.1+vec3(1.76,.57,2.81)*laser(v+.664,.082);
        if(k>1.5)col=hot+vec3(1.27,.923,1.77)*slash;
        extent*=1.-.37*step(.79,noise);
    }
    float erode=1.-smoothstep(.82,1.36,a*2.42+.74*(.58-noise));
    ALBEDO=col*energy;
    ALPHA=clamp(alive*extent*erode,0.,1.);
}
