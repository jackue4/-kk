// 0: camera plane, 1: face the camera around local Y, 2: floor, 3: local XY.
// Axis sheets grow from the origin. Extent is expressed in local metres.
uniform int facing = 0;
uniform vec2 extent = vec2(1.0);
uniform float clock;
uniform float power = 1.0;
uniform vec4 ctrl = vec4(0.0);
void vertex() {
	vec2 p = (vec2(UV.x,1.0-UV.y)-0.5)*extent;
	if (facing == 0) {
		VERTEX = vec3(p,0.);
		MODELVIEW_MATRIX = mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.),
			vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.),vec4(0.,0.,1.,0.),MODELVIEW_MATRIX[3]);
	} else if(facing == 1) {
		vec3 axis = MODELVIEW_MATRIX[1].xyz;
		vec3 side = cross(axis, -MODELVIEW_MATRIX[3].xyz);
		side = length(side) < 0.00001 ? vec3(1.,0.,0.) : normalize(side);
		VERTEX = vec3(p.x,p.y+extent.y*0.5,0.0);
		MODELVIEW_MATRIX[0] = vec4(side * length(MODELVIEW_MATRIX[0].xyz),0.);
	} else if(facing == 2) {
		VERTEX = vec3(p.x,0.,-p.y);
	} else {
		VERTEX = vec3(p,0.);
	}
}
