#version 120

uniform float osg_SimulationTime;
uniform float intensity;
uniform float airspeed;
uniform float g_load;
uniform float aoa;
uniform float roll_rate;

varying vec2 uv;
varying vec3 vN;
varying vec3 vV;
varying float dist;

void main() {
    uv = gl_MultiTexCoord0.xy;
    float u = uv.x;

    // Zero slope at wingtip (leaves cleanly in line with wingtip for ~2.5m),
    // then curves gracefully into a clear natural parabola aft!
    float p = max(u - 0.08, 0.0) / 0.92;
    float p2 = p * p;
    float p3 = p2 * p;

    // Smooth parabolic bend from flight-path G-load & wing downwash
    float g_excess = clamp(g_load - 1.0, -2.0, 8.5);
    float spd_scale = clamp(260.0 / max(airspeed, 140.0), 0.60, 1.35);
    float bend_z = -(0.60 + g_excess * 0.30) * p2 * spd_scale;

    // Organic gentle aft wake diffusion & subtle Crow shimmer (zero near wingtip)
    float t = fract(osg_SimulationTime * 0.36) * 20.943951;     // fixed speed, 2.1 and 1.8 times this are whole turns
    float wave_y = sin(u * 10.0 - t * 2.1) * 0.055 * p3;
    float wave_z = cos(u * 8.5  - t * 1.8) * 0.045 * p3;

    // Subtle roll-rate helical trail deflection
    float side = (gl_Vertex.y >= 0.0) ? 1.0 : -1.0;
    float roll_dz = clamp(roll_rate, -2.5, 2.5) * side * 0.55 * p2;

    // Subtle inward vortex rollup toward fuselage wake
    float rollup_y = -side * (0.28 + 0.06 * max(g_excess, 0.0)) * p2;

    // Soft radial diffusion along the aft trail (razor-thin at tip -> misty halo aft)
    vec3 nrm = normalize(gl_Normal + vec3(0.0, 0.0, 0.0001));
    float expand = 0.055 * p * sqrt(max(p, 0.0));

    vec4 pos = gl_Vertex + vec4(nrm * expand, 0.0);
    pos.y += rollup_y + wave_y;
    pos.z += bend_z + roll_dz + wave_z;

    vec4 vp = gl_ModelViewMatrix * pos;
    vN   = normalize(gl_NormalMatrix * gl_Normal);
    vV   = normalize(-vp.xyz);
    dist = length(vp.xyz);

    gl_Position = gl_ModelViewProjectionMatrix * pos;
}
