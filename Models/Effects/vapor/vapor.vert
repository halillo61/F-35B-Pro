#version 120

uniform float osg_SimulationTime;
uniform float intensity;
uniform float airspeed;
uniform float layer;

varying vec2 uv;
varying vec3 vN;
varying vec3 vV;
varying float dist;

void main() {
    uv = gl_MultiTexCoord0.xy;

    // Gentle aerodynamic billowing along normal (100% GLSL 120 portable, no VTF)
    float speed = max(airspeed, 80.0) * 0.012;
    float t = osg_SimulationTime * speed;
    float edgeMask = sin(uv.x * 3.14159) * sin(uv.y * 3.14159);
    float wave = sin(uv.x * 10.0 - t * 3.2 + layer * 2.1) * 0.6
               + cos(uv.y * 14.0 + uv.x * 6.0 - t * 2.4) * 0.4;
    float disp = wave * (0.015 + 0.035 * layer) * intensity * edgeMask;

    vec4 pos = gl_Vertex + vec4(normalize(gl_Normal) * disp, 0.0);
    vec4 vp  = gl_ModelViewMatrix * pos;

    vN   = normalize(gl_NormalMatrix * gl_Normal);
    vV   = normalize(-vp.xyz);
    dist = length(vp.xyz);

    gl_Position = gl_ModelViewProjectionMatrix * pos;
}
