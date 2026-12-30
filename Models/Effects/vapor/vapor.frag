#version 120
#extension GL_ARB_shader_texture_lod : enable

// Neighbouring pixels read far apart places of the pictures. Level 0 is asked for directly, otherwise mipmaps and
// anisotropic filtering smear the cloud into stripes.
#ifdef GL_ARB_shader_texture_lod
#define PICTURE(t, uv) texture2DLod(t, uv, 0.0)
#else
#define PICTURE(t, uv) texture2D(t, uv, -10.0)
#endif

// Vapour over the wing, the shoulders and the fins in a hard turn.
// The ray of every pixel is followed through the box. vapor-map.png holds the shape of the upper surface, so the cloud
// lies on the airframe, has a thickness and is hidden behind it. Built by tools/effects/build_vapor.py.

uniform sampler2D mapTex;
uniform sampler2D flowTex;
uniform sampler2D noiseTex;
uniform float osg_SimulationTime;
uniform float rootLevel;        // 0..1 cloud at the shoulders and the wing root
uniform float wingLevel;        // 0..1 cloud over the whole wing and at the fins

varying vec3 pos;
varying vec3 eye;
varying vec3 sun;

const vec3 BOX0 = vec3(-2.9, -5.7, 0.25);
const vec3 BOX1 = vec3( 8.2,  5.7, 3.05);
const int  STEPS = 34;

// repeats with every whole number, both slices with one read
float noise(vec3 p) {
    p = fract(p);
    float z = p.z * 64.0, k = floor(z);
    vec2 cell = vec2(mod(k, 8.0), floor(k / 8.0));
    vec2 rg = PICTURE(noiseTex, (cell + clamp(p.xy, 0.0078, 0.9922)) / 8.0).ra;
    return mix(rg.r, rg.g, z - k);
}

// fin: leading edge, chord and distance from the middle at a height
vec3 fin(float z) {
    float q = (z - 0.52) / 2.27;
    return vec3(3.51 + 1.58 * q, 2.36 - 0.86 * q, 1.23 + 0.85 * q);
}

// distance at which the ray meets the fin on one side
float finHit(vec3 o, vec3 d, float side) {
    float a = d.y * side - 0.3744 * d.z;
    if (abs(a) < 0.0001) return 1000.0;
    float t = (1.23 + 0.3744 * (o.z - 0.52) - o.y * side) / a;
    vec3 p = o + d * t;
    vec3 f = fin(p.z);
    return (t > 0.0 && p.z > 0.5 && p.z < 2.79 && p.x > f.x && p.x < f.x + f.y) ? t : 1000.0;
}

void main() {
    float root = clamp(rootLevel, 0.0, 1.0);
    float wing = clamp(wingLevel, 0.0, 1.0);
    if (max(root, wing) < 0.01) discard;

    float dist = length(pos - eye);
    vec3 d = (pos - eye) / dist;
    vec3 inv = 1.0 / (d + vec3(0.00001));
    vec3 far3 = max((BOX0 - eye) * inv, (BOX1 - eye) * inv);
    float t = dist;
    float end = min(min(far3.x, min(far3.y, far3.z)), min(finHit(eye, d, 1.0), finHit(eye, d, -1.0)));

    float flow = fract(osg_SimulationTime * 9.0 * 0.21) / 0.21;      // metres, starts again where the noise repeats
    float jitter = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float reach = 0.30 + 0.95 * wing;        // how far aft the cloud lasts, 0.5 is the trailing edge
    float through = 1.0;                     // light that still comes through
    float lit = 0.0;
    float last = 0.0;                        // height above the surface at the step before
    float hard = smoothstep(0.35, 1.0, wing);
    t += jitter * 0.14;

    for (int i = 0; i < STEPS; i++) {
        if (t > end || through < 0.08) break;
        vec3 p = eye + d * t;
        float ya = abs(p.y);
        vec2 at = vec2((p.x + 3.5) / 13.0, ya / 6.0);
        vec2 m = PICTURE(mapTex, at).ra;       // height, thickness
        vec2 w = PICTURE(flowTex, at).ra;      // strength, place along the flow
        float h = p.z - (m.x * 3.0 - 1.0);
        float body = m.y * 3.0;
        // stop at the airframe: inside it, or through a thin part of it since the last step
        if (body > 0.02 && ((h < 0.0 && h > -body) || last * h < 0.0)) break;
        last = h;

        // cloud over the wing: starts at the leading edge, grows aft and breaks up
        float s = w.y * 2.0;
        float power = mix(wing * 0.45, max(root, wing), smoothstep(0.60, 1.0, w.x)) * w.x;
        float thick = (0.10 + 0.55 * w.x * w.x * smoothstep(0.0, 0.7, s)) * (0.6 + 0.4 * wing) + 0.06 * s;
        float env = power * smoothstep(0.0, 0.16, s) * (1.0 - smoothstep(reach * 0.15, reach * 1.3, s))
                  * (1.0 - smoothstep(0.0, 1.0, h / thick)) * (body > 0.02 ? step(0.0, h) : smoothstep(-0.25, 0.0, h));

        // smooth veils on both sides of the fins and a thread from their tips
        vec3 f = fin(clamp(p.z, 0.5, 2.79));
        float c = (p.x - f.x) / f.y;
        float off = abs(ya - f.z);
        float up = clamp((p.z - 0.5) / 2.29, 0.0, 1.0);
        float wide = 0.10 + 0.30 * clamp(c, 0.0, 1.5);
        float veil = smoothstep(-0.02, 0.22, c) * (1.0 - smoothstep(0.55, 1.55, c)) * (1.0 - smoothstep(0.0, wide, off))
                   * smoothstep(0.10, 0.55, up) * (1.0 - smoothstep(2.6, 2.95, p.z));
        float thread = smoothstep(0.1, 0.5, c) * (1.0 - smoothstep(0.0, 0.17, length(vec2(ya - 2.08, p.z - 2.76))));

        // long steps through clear air, short ones in the cloud and at the fins
        float fine = 0.14 + 0.14 * smoothstep(0.15, 0.8, thick);
        float toFin = (hard > 0.0) ? off * 0.7 + max(3.4 - p.x, 0.0) * 0.7 + max(0.8 - p.z, 0.0) + 0.09 : 9.0;
        float dt = clamp(min(max(h - thick, max(-0.3 - h, 0.0)) * 0.8, toFin), fine, 1.2);
        if (h > 0.0 && d.z < -0.05) dt = min(dt, max(h / -d.z, 0.02));      // the last step ends on the surface
        float tail = max(veil * 0.55, thread) * hard;
        if (max(env, tail) > 0.01) {
            // drawn out along the flow where the cloud starts, round puffs further aft
            float puff = smoothstep(0.10, 0.75, s);
            vec3 q = vec3((p.x - flow) * 0.21, p.y * 0.40, p.z * 0.40 - 0.10 * p.x);
            float n = noise(q);
            float n1 = n * mix(0.50, 0.66, puff) + noise(q * vec3(1.0 + 2.0 * step(0.5, puff), 3.0, 3.0) + 0.37) * mix(0.50, 0.34, puff);
            // a soft mist, the noise only makes it uneven and tears it a little further aft
            float torn = smoothstep(mix(0.0, 0.30, puff), 1.05, n1 + 0.25 * env);
            float dens = env * (0.22 + 0.78 * torn) * 5.6 + tail * (0.25 + 1.3 * n1 * n1) * 0.9;
            if (dens > 0.005) {
                // darker where more cloud lies towards the sun
                float n2 = noise(q + sun * vec3(0.21, 0.40, 0.40) * 0.35);
                float light = clamp(0.70 + 0.75 * (n - n2) + 0.25 * clamp(h / thick, 0.0, 1.0), 0.42, 1.0);
                float a = 1.0 - exp(-dens * dt);
                lit += through * a * light;
                through *= 1.0 - a;
            }
        }
        t += dt;
    }

    float alpha = (1.0 - through) * (1.0 - smoothstep(1400.0, 2400.0, dist));
    if (alpha < 0.004) discard;

    float shade = lit / max(1.0 - through, 0.001);
    // white in the sun, grey-blue in the shade, dark at night
    vec3 col = gl_LightSource[0].ambient.rgb * 0.42 + gl_LightSource[0].diffuse.rgb * shade * (0.45 + 0.26 * smoothstep(-0.5, 0.2, sun.z))
             + gl_LightSource[0].diffuse.rgb * 0.12 * pow(max(dot(d, sun), 0.0), 6.0);
    // mist stays translucent even where the view runs along the whole layer, as from behind
    gl_FragColor = vec4(clamp(col, 0.0, 1.0), alpha * 0.66);
}
