#version 120

// Vapour over the wing: the box is only the place where vapor.frag looks for the cloud
varying vec3 pos;       // on the box, in metres: x aft, y right, z up
varying vec3 eye;       // camera in the same system
varying vec3 sun;       // direction to the sun

void main() {
    pos  = gl_Vertex.xyz;
    eye  = (gl_ModelViewMatrixInverse * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    vec3 lp = gl_LightSource[0].position.xyz;
    sun  = (dot(lp, lp) > 0.0001) ? normalize((gl_ModelViewMatrixInverse * vec4(lp, 0.0)).xyz) : vec3(0.0, 0.0, 1.0);
    gl_Position = ftransform();
}
