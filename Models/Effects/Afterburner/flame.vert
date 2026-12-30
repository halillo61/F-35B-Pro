#version 120

// Afterburner: the shapes are only the places where flame.frag looks for the fire
varying vec3 pos;       // metres, x aft from the nozzle exit
varying vec3 eye;       // camera in the same system

void main() {
    pos = gl_Vertex.xyz;
    eye = (gl_ModelViewMatrixInverse * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    gl_Position = ftransform();
}
