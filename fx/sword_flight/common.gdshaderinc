#include "res://fx/sword_light/noise.gdshaderinc"

uniform int style=0;
uniform vec3 pigment;
uniform vec3 accent;
uniform vec3 base_tone;
uniform float energy=1.;
uniform float age=0.;
uniform float seed=0.;
uniform float phase=0.;
uniform float shock=0.;
uniform float fade=0.;
uniform float detail=1.;
const vec3 PEARL=vec3(1.44,1.52,1.68);
vec2 rot(vec2 p,float a){
    float c=cos(a); float s=sin(a);
    return vec2(c*p.x-s*p.y,s*p.x+c*p.y);
}
float bell(float p){return exp2(-p*p);}
float jag(float f,float channel){
    float i=floor(f);
    return mix(h2(vec2(i,channel)),h2(vec2(i+1.,channel)),fract(f))-.5;
}
float bolt(float p,float key) {
    return jag(p*9.,key)+.41*jag(p*23.,key+5.)+.16*jag(p*57.,key+21.)+.09*jag(p*137.,key+11.);
}
float dot_grid(vec2 uv, float s){
    vec2 px=fwidth(uv);
    float aa=max(.015,.49*max(px.x,px.y));
    uv.x+=.5*mod(floor(uv.y),2.);
    float d=length(fract(uv)-.5);
    return (1.-smoothstep(s-aa,s+aa,d))*(1.-smoothstep(.55,1.48,aa));
}
float laser(float d,float w){
    float slope=clamp(.55*fwidth(d),.0004,.26);
    return (1.-smoothstep(max(.0,w-slope),w+slope,abs(d)))*min(1.,(w*1.87)/slope);
}
