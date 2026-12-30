// Continuous value noise. Coordinates are in the local space of each cut.
float h2(vec2 p) {
    vec3 t = fract(p.xyx * vec3(.1031,.1030,.0973));
    t += dot(t,t.yzx + 33.33);
    return fract((t.x+t.y)*t.z);
}
float n2(vec2 p) {
    vec2 id = floor(p);
    vec2 f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(h2(id),h2(id+vec2(1,0)),f.x),
               mix(h2(id+vec2(0,1)),h2(id+vec2(1,1)),f.x),f.y);
}
float fb(vec2 p) {
    return n2(p)*.57 + n2(p*2.17+9.7)*.29 + n2(p*4.09-7.2)*.14;
}
float sq(float v) { return v*v; }
float line(float x, float w) {
    float d=max(fwidth(x)*.65, .00008);
    return 1.0 - smoothstep(max(w-d,0.0),w+d,abs(x));
}
float pulse(float a, float b, float c, float d, float t) {
    return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t));
}
