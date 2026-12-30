shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
varying flat vec4 data;
varying flat vec3 tint;


void vertex() {
    data=INSTANCE_CUSTOM;
    tint=COLOR.rgb;
    vec2 extent=vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
    float a=data.y;
    vec2 xy=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*(VERTEX.xy*extent);
    if (data.x<3.5) {
        POSITION=PROJECTION_MATRIX*(VIEW_MATRIX*MODEL_MATRIX[3]+vec4(xy,0.,0.));
    } else {
        POSITION=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.0);
    }
}
float gs(float h) { return exp2(-h*h); }
void fragment(){
    float k=data.x;
    vec2 xy=vec2(UV.x*2.-1.,1.-UV.y*2.);
    vec2 p=abs(xy);
    float r=length(xy);
    float a=0.;
    float b=0.;
    if(k<.5) {
        a=.43*gs(r*3.1)+.61*gs(r*6.3);
    } else if(k<1.5) {
        a=gs(p.y*5.1)*(1.-smoothstep(0.,.98,p.x))+.17*gs(p.y*1.9)*gs(p.x*2.8);
        b=gs(p.y*16.)*gs(p.x*2.35);
    } else if(k<2.5) {
        a=1.-smoothstep(.89,1.02,sqrt(p.x)+sqrt(p.y));
        b=gs(r*9.)+gs(p.x*24.)*gs(p.y*2.1)+gs(p.y*28.)*gs(p.x*2.);
        a+=.3*gs(r*3.8);
    } else if(k<3.5) {
        float d=p.x+abs(xy.y-.18*xy.x)*1.34;
        a=(1.-smoothstep(.88,1.,d))*(.5+step(xy.y,.0)*.57);
        b=.67*(1.-smoothstep(.12,.65,d));
    } else {
        float blade=abs(xy.y+.19*xy.x)+abs(xy.x-.24)*.74;
        float outer=1.-smoothstep(.52,.64,blade);
        a=outer*(.39+.71*step(xy.x*.07,xy.y))+.28*gs(r*2.1);
        b=outer*(.22+.51*step(.35,xy.x));
    }
    ALBEDO=(tint*a+mix(tint,vec3(1.),.63)*b)*data.z;
    ALPHA=(1.-smoothstep(.83,1.,r));
}
