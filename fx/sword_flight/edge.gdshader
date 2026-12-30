shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
#include "common.gdshaderinc"
varying flat float sheet;
varying vec3 coords;
varying float strength;

// The leading edge is a blade in local space. Width and tip sweep are independent.
// Each family is made of differently cut leaves, rather than a recoloured texture.
void vertex(){
    float k=UV2.x;
    sheet=k;
    float u=UV.x;
    float a=(u-.5)*PI;
    float v=UV.y*1.57-.19;
    float c=max(0.,cos(a));
    float y=sin(a);
    float front=1.-c;
    float z=0.;
    float w=.38;
    float bank=.0;
    float gate=1.;
    float push=smoothstep(.0,.75,phase);
    float gap=sin(phase*PI);
    float side=mod(k,2.)<.5?1.:-1.;
    vec3 p=vec3(0.);
    if (style==0) {
        // Forged sun: chisel bevel, dark gutter, two wandering hairlines.
        w=(.042+.381*c)*(.94+.16*y);
        front=front*.995-.042*y;
        z=.076*sin(a*2.7);
        if(k==1.){
            front+=.089+.447*c*(1.+.22*gap); y*=.965;
            z=-.145-.07*c; w=.012+.086*c;
        }else if(k>1.){
            front+=k==2.?-.049+.031*sin(6.*a+age*8.) : .312+.48*c;
            y*=k==2.?1.065:.86;
            w=.019+.003*c; z=side*.127;
            gate=smoothstep(-.74,.07,sin(a*4.4+age*13.+k*1.67));
        }
    } else if(style==1){
        // Broken sabre: kinked, forked branches, crackling channels.
        float h=abs(y);
        front=.37*h+.18*h*h+.85*pow(h,5.)+.153*y;
        float kink=smoothstep(.40,.433,h)*(1.-smoothstep(.453,.788,h));
        front+=.18*kink;
        z=-.147*sin(a*2.38);
        w=.039+.34*c*(1.-.2*kink);
        if(k<.5){ y*=1.05; }
        else if(k<2.5){
            side=k<1.5?1.:-1.;
            y=side*mix(.16,.97,u);
            front=.128+1.194*u-.125*sin(4.1*u)+.175*smoothstep(.31,.34,u)-.13*smoothstep(.68,.83,u);
            front+=.061*side-.19*gap;
            z=side*(.18+.164*u);
            w=mix(.21,.008,u);
            gate=smoothstep(.0,.14,u);
        } else{
            front+=(k==3.?-.082:.37)+.33*bolt(u,seed+k+floor(age*19.));
            y*=1.13;
            w=.019+.012*c; z=.214*side;
        }
    } else if(style==2){
        // A pair of leafy sickles. The tips converge exactly on contact.
        float wing=mod(k,2.)<.5?1.:-1.;
        float d=floor(k*.5);
        float opening=sin(phase*PI)*(.39-.035*d);
        float b=mix(-1.09,1.54,u);
        y=wing*(.333+.604*sin(b)+opening);
        front=.73*(1.-cos(b))+.031*sin(phase*7.+wing)*gap;
        front+=.058*d+.213*d*max(0.,cos(b))+.064*d;
        z=wing*(.13*sin(b)+.33*gap)+(.16*d-.093)*cos(b);
        w=(.03+.32*pow(max(0.,sin(PI*u)),.76))*((d<.5)?1.:(d<1.5?.27:.081));
        bank=wing*(.31-.74*u);
        if(d>0.){y*=1.02-.094*d;gate=smoothstep(.0,.3,u);}
        if(d==1.) {
            float link=bolt(u,seed+5.*k+floor(age*24.));
            y=(u-.5)*2.*(.279+.46*gap);
            z=.15*cos(3.13*u)*gap;
            front=.157+.153*link+.23*abs(sin(3.14159*u))*(k-2.4)+.066*gap;
            w=.018+(k==2.?.015:.0);
            bank=.0;
            gate=.46+.47*smoothstep(.0,.32,gap);
        }
        if(d==2.){front+=.111*sin(6.3*u);w*=1.64;}
    } else if(style==3){
        // Comb of fire. The upper tongue rolls over the flanks of a low sweep.
        front=front*(1.186+.137*y)-.167*y+.039*sin(a*5.+age*21.);
        y*=1.13;
        w=.087+.389*pow(c,.63);
        z=.097*sin(5.4*a+age*10.);
        if(k>0.){
            float j=(k-1.)/3.;
            float t=sin((u-.5)*2.86);
            y=t*(.726-.21*j)+side*(.212+.219*j);
            front=.054+.176*j+.817*(1.-cos(t*1.74))+.077*sin(u*6.+k+age*17.);
            front+=(1.-u)*(.41+.139*k);
            z=side*(.088+.043*k)+.19*sin(5.*u+age*11.);
            w=(.026+(.401-.198*j)*c);
            gate=.93-.12*j;
        }
        bank=-.07+.17*sin(4.*u+age*11.);
    } else if(style==4){
        // Scissor pair. Counter-rotating cyan and magenta cutting planes.
        float wing=mod(k,2.)<.5?1.:-1.;
        float d=floor(k*.5);
        float roll=wing*(.51+.27*cos(phase*PI));
        float chord=sin(a)*1.055;
        front=.665*(1.-c)+.11*d;
        y=chord+.24*gap*wing;
        front+=.068*wing*gap;
        w=.018+.29*c;
        if(d>.5){
            w=d<1.5?.046:.017;
            front+=(d<1.5?.245:-.293)*(.27+.73*c);
            y*=d<1.5?.964:1.12;
        }
        z=.51*wing*chord+.153*wing*gap;
        vec2 sc=rot(vec2(front,y),roll);
        front=sc.x+.096;
        y=sc.y;
        bank=roll;
    } else if(style==5){
        // Aurora: one long swept point, a shorter inside curl and a silken undercut.
        front=.867*(1.-c)+.27*y+.38*pow(max(0.,y),3.);
        y*=1.06;
        w=.028+.364*pow(c,1.48)*(.972+.36*y);
        z=.244*sin(a*2.4+phase*3.);
        if(k==1.){
            float b=mix(.037,2.83,u);
            front=.083+.981*(1.-cos(b));
            y=.115-.664*sin(b)+.338*u;
            w=(.012+.135*c); z=-.22+.49*u;
            gate=smoothstep(.0,.176,u);
        }else if(k>1.){
            front+=k==2.?-.075:.125+.435*c;
            y*=k==2.?1.071:.934;
            z+=.14*side;
            w=.024+.014*c;
            gate=.35+.62*smoothstep(-.62,.68,sin(9.2*u+3.*k+age*6.7));
        }
        bank=.19*sin(PI*u);
    } else if(style==6){
        // Folded ice and two separate ricocheting pairs of crystal fins.
        y=u*2.-1.;
        float h=abs(y);
        front=.92*h+.485*max(0.,h-.53);
        w=.484-.439*h;
        z=.01+.275*h-.196*abs(v-.288);
        if(k==1.){
            front+=.274+.282*(1.-h);
            z=-.164;w=.069+.095*(1.-h);
        } else if(k>1.){
            float d=floor(k*.5)-1.;
            y=side*(.14+.105*d+u*(.864-.19*d));
            front=.172+.357*d+.192*gap+u*(1.21+.145*d);
            z=side*(.183+.25*d+gap*.229);
            w=(.03+.235*(1.-d*.41)*min(u*4.,(1.-u)*1.26));
            bank=side*.18;
            gate=smoothstep(.0,.059,u);
        }
    } else {
        // Eclipsed moon: continuous inky belly and two taut, lit strings.
        front=.886*(1.-c)-.027*y;
        w=.04+.447*c;
        z=.088*sin(a*2.);
        if(k==1.){
            front+=.064+.523*c;
            w=.025+.138*c;
            y*=.947; z=-.139;
        } else if(k==2.){
            front+=-.073+.025*sin(4.5*a+age*9.);
            w=.014; y*=1.067; z=.093;
        } else if(k>=3.){
            float t=abs(2.*u-1.);
            float pull=.515+.278*smoothstep(.0,.40,phase)-.592*smoothstep(.37,.76,phase);
            front=.87-pull*(1.-t)+.085*(k-3.);
            y*=.976-.093*(k-3.);
            w=.018+.003*(k-3.);
            z=(k-3.5)*.363;
        }
    }
    float erode=fade*fade;
    front+=.074*shock*c+.12*erode*(.5+sin(4.*a+seed));
    vec2 bevel=rot(vec2(w*v*(1.+.16*shock),.0),bank);
    p=vec3(front+bevel.x,y+bevel.y,z+.094*w*sin(v*PI));
    p.z+=.12*erode*sin(3.*a+seed+k);
    VERTEX=p;
    coords=vec3(u,v,sin(a));
    strength=gate;
}

void fragment(){
    float u=coords.x;
    float v=coords.y;
    float y=coords.z;
    float flatness=max(.0,sin(PI*u));
    float front=1.-smoothstep(.0,.272,max(v,.0));
    float key=seed+sheet*2.671;
    float drift=age*3.3;
    float motion=u*6.+.36*drift;
    float fine=n2(vec2(u*25.+key,v*41.-drift*2.));
    float bands=fb(vec2(motion+key,v*6.8-drift*1.36));
    float flake=fb(vec2(10.*u+key,2.4*v-drift)+.19*bands);
    float lip=.94+.156*(flake-.5)+.068*(fine-.5);
    float av=clamp(.48*fwidth(v),.002,.38);
    float edge=laser(v-.026,.024);
    float alloy=laser(v-.128-.012*bands,.013);
    float alpha=pulse(-av,av,lip-av,lip+av,v);
    float trim=smoothstep(.002,.19,flatness);
    float heat=clamp(.23+.37*flatness+.23*bands+.18*front-.27*v+.09*sin(8.*u-drift),0.,1.);
    float central=bell((y+.103*sin(drift+key))*(2.46+shock));
    vec3 rgb=vec3(.0);
    vec3 hot=accent;
    vec3 cold=pigment;
    bool thin=sheet>1.5;
    if(style==0) {
        float bevel=.29+.11*bands+.096*flatness;
        float gold=1.-smoothstep(bevel-.07,bevel+.21,v);
        rgb=mix(vec3(.131,.014,.001),pigment*1.361,gold*.82+.136*bands);
        rgb=mix(rgb,vec3(1.61,.98,.23),.217*bands+.695*front);
        rgb+=vec3(1.2,.813,.26)*(edge*1.7+alloy+.38*central*front);
        rgb+=vec3(.96,.55,.125)*laser(v-bevel-.03,.016)*smoothstep(.27,.54,flake);
        rgb+=vec3(.87,.305,.027)*smoothstep(.531,.75,fine)*smoothstep(.5,.75,bands);
        rgb*=1.-.72*pulse(.535,.59,.65,.694,v+.074*flake);
        if(sheet==1.){rgb=mix(base_tone,accent*1.74,front+.197*bands);alpha*=smoothstep(.12,.52,flatness);}
    }else if(style==1){
        float ink=1.-smoothstep(.216,.759,v+.21*(.41-flake));
        rgb=mix(vec3(.039,.003,.195),vec3(.224,.027,1.26),ink);
        rgb=mix(rgb,vec3(.43,.751,1.96),front*.825+bands*.243);
        float vein=bolt(u,seed+floor(age*17.));
        rgb+=vec3(.79,.95,1.7)*(1.36*edge+.623*alloy+.63*central*front);
        rgb+=vec3(.97,1.17,2.)*laser(v-.52-.47*vein,.018)*(.32+.72*bands);
        rgb*=1.+.14*sin(u*95.+drift);
        if(sheet<=2.) thin=false;
        if(sheet>0. && !thin) alpha*=.75+.24*front;
    }else if(style==2){
        float leaf=bell((v-.19)*3.35);
        float midrib=laser(v-.37-.11*sin(PI*u),.022);
        float vein=laser(fract(14.*u+.523*v+.18*flake)-.5,.032);
        rgb=mix(vec3(.002,.111,.077),vec3(.076,1.18,.53),leaf+.217*flake);
        rgb=mix(rgb,vec3(.869,1.36,.29),front*.51+.45*flatness*bands);
        rgb+=vec3(.846,1.27,.496)*(.985*edge+.51*alloy+midrib+.293*vein*front);
        rgb+=vec3(.26,.43,.19)*dot_grid(vec2(u*62.,v*8.),.183)*detail;
        alpha*=.85+.15*front;
        if(thin){hot=accent;cold=vec3(.084,.85,.34);}
    }else if(style==3){
        thin=false;
        float fire=fb(vec2(u*8.+key+.197*bands,v*2.6-drift*3.1));
        float tongue=1.18+.88*(fire-.5)+.34*(fine-.5)+.131*sin(82.*u+key);
        float tear=smoothstep(.14,.72,flake+.13*fire-.27*v+.22*flatness);
        float bite=v+.083*(.5-bands)+.028*sin(u*52.+key);
        float coal=1.-smoothstep(.0,.94,bite+.41*(.51-fire)+.17*sheet);
        rgb=mix(vec3(.379,.006,.0),vec3(1.52,.079,.002),tear);
        rgb=mix(rgb,vec3(1.982,.53,.018),coal);
        rgb=mix(rgb,vec3(2.16,1.33,.312),smoothstep(.617,.947,coal+.116*bands));
        rgb+=vec3(1.16,.791,.23)*(edge+.53*alloy+.5*bell((v-.171)*9.))*max(.34,flatness);
        alpha=pulse(-.068,.0,tongue-.126,tongue+.076,bite)*mix(tear,1.,coal);
        alpha*=max(.14,1.-sheet*.151);
        if(sheet>.5)alpha*=smoothstep(.13,.54,fire+.21*flake);
    }else if(style==4) {
        bool pink=mod(sheet,2.)>=1.;
        hot=pink?vec3(1.35,.06,.83):vec3(.0,.84,1.27);
        cold=pink?vec3(.205,.003,.749):vec3(.042,.036,.99);
        float light=1.-smoothstep(.14,.88,v+.156*bands);
        rgb=mix(cold*.39,hot,light);
        float check=dot_grid(vec2(u*95.,v*10.1),.228);
        float bars=step(.64,h2(vec2(floor(u*53.),floor(9.*v)+floor(age*15.))));
        rgb+=hot*bars*.24;
        rgb+=vec3(.976,.731,1.22)*(.93*edge+.491*alloy+.469*check*detail);
        rgb+=vec3(.531,.59,.672)*laser(v-.774+.17*cos(u*5.),.023);
        rgb+=vec3(.382,.48,.941)*central*front;
        alpha*=.94-.08*v;
    }else if(style==5) {
        float mixup=smoothstep(.17,.818,u+.28*(bands-.5)+.167*sin(4.*u-drift));
        hot=mix(vec3(.31,.958,1.38),vec3(.729,.143,1.68),mixup);
        cold=mix(vec3(.025,.137,.622),vec3(.25,.003,.58),mixup);
        float inner=1.-smoothstep(.21,.969,v+.217*(.5-flake));
        rgb=mix(cold,hot,inner);
        float silk=laser(v-.36-.24*sin(u*6.+drift*.39),.038);
        rgb+=vec3(.453,.937,.961)*(edge+alloy*.27+silk*.62);
        rgb+=vec3(.497,.88,.689)*central*front;
        alpha*=.74+.22*inner;
        if(sheet==1.) alpha*=.74;
    }else if(style==6){
        thin=false;
        float cut=abs(y);
        float facet=step(.39+.17*cut+.08*sin(7.*u),v);
        float face=fract(2.091*cut-.67*v+1.33*max(.0,cut-.393*v)+.051*sheet);
        float bevel=step(.725,face);
        float cutflat=step(.72,v+.079*cut);
        float shine=pow(1.-abs(fract(cut*.93-.91*phase+.08*sheet+.17*v)*2.-1.),5.);
        rgb=mix(vec3(.163,.383,1.23),vec3(.103,.014,.719),facet);
        rgb=mix(rgb,vec3(.043,.013,.245),cutflat*.773);
        rgb+=vec3(.12,.134,.264)*bevel;
        rgb+=vec3(.167,.267,.511)*step(v,.255+.73*cut)*step(.235,cut);
        rgb*=1.-.47*pulse(.28,.31,.55,.58,v+.079*cut-.12*facet);
        rgb+=vec3(.84,1.,1.62)*(.89*edge+.39*front+.159*alloy+shine*.61);
        rgb+=vec3(.513,.699,.964)*laser(face-.66,.014)*(.27+shine);
        if(sheet>=2.)rgb*=.746+.209*sin(key+.7*drift)+.058*sheet;
        alpha=pulse(-av,av,.98-av,1.+av,v);
    }else{
        vec3 ink=mix(vec3(.003,.001,.022),vec3(.021,.002,.12),smoothstep(.30,.72,bands));
        rgb=mix(ink,vec3(.119,.007,.423),front*.97);
        rgb+=vec3(.976,.113,.829)*(2.22*edge+.411*front);
        rgb+=vec3(1.84,1.15,1.69)*laser(v-.069,.019);
        rgb+=vec3(1.21,.44,1.62)*laser(v-.186,.014)*(.49+.84*flatness);
        rgb+=vec3(.29,.002,.56)*laser(v-.78+.07*bands,.042);
        if(sheet==1.){rgb=mix(vec3(.077,.014,.264),ink,front)+vec3(.522,.013,.917)*edge;alpha*=.91;}
        if(sheet>=2.) {hot=sheet<3.5?accent:vec3(.583,.179,1.22);cold=base_tone;}
    }
    if(thin){
        rgb=mix(cold,hot*1.6,.37+.636*flatness)+hot*bell((v-.49)*3.6)*.91;
        alpha=pulse(-.14,.28,.72,1.14,v)*(.59+.34*bands);
    }else{
        rgb+=PEARL*front*(.092+.576*central+.613*shock);
        rgb*=.76+.24*smoothstep(.04,.52,flatness);
    }
    float fracture=fade*1.44+.31*abs(y)+.092*v-.58*flake-.19*fine;
    float intact=1.-smoothstep(.37,.888,fracture);
    ALBEDO=max(vec3(.0),rgb)*energy;
    ALPHA=clamp(alpha*trim*strength*intact,0.,1.);
}
