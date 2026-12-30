#version 120
#extension GL_ARB_shader_texture_lod : enable

// Afterburner. inside = 1: the fire that fills the duct. inside = 0: the plume behind the nozzle with its shock diamonds.
// Shapes from tools/effects/build_flame.py, noise from the vapour. Colours are premultiplied.
#ifdef GL_ARB_shader_texture_lod
#define PICTURE(t, uv) texture2DLod(t, uv, 0.0)
#else
#define PICTURE(t, uv) texture2D(t, uv, -10.0)
#endif

uniform sampler2D noiseTex;
uniform float osg_SimulationTime;
uniform float inside;

varying vec3 pos;
varying vec3 eye;

float noise(vec3 p) {
    p = fract(p);
    float z = p.z * 64.0, k = floor(z);
    vec2 cell = vec2(mod(k, 8.0), floor(k / 8.0));
    vec2 rg = PICTURE(noiseTex, (cell + clamp(p.xy, 0.0078, 0.9922)) / 8.0).ra;
    return mix(rg.r, rg.g, z - k);
}

// colour of the glow, taken from daylight film: nearly black red, ember red, orange, pale yellow only at the hottest spots
vec3 ember(float heat) {
    vec3 c = mix(vec3(0.10, 0.018, 0.010), vec3(0.62, 0.17, 0.075), smoothstep(0.0, 0.38, heat));
    c = mix(c, vec3(0.95, 0.43, 0.17), smoothstep(0.34, 0.68, heat));
    return mix(c, vec3(1.0, 0.76, 0.46), smoothstep(0.70, 1.05, heat));
}

// Heat at a place in the duct. Everything is arranged round the engine axis and nothing moves sideways:
// 15 fixed vanes with a sheet of flame between each pair, a ring where the fuel burns, and streaks that rush straight aft.
float burner(vec3 p, float r, float time, float deep) {
    vec2 dir = p.yz / max(r, 0.02);
    float sector = abs(fract(atan(p.z, p.y) * 2.38732 + 0.5) - 0.5) * 2.0;           // 0 on a vane, 1 between two (15 / 2 pi)
    float sheet = smoothstep(0.02, 0.30, sector);
    float ring = (0.36 + 0.64 * smoothstep(0.05, 0.27, r)) * (1.0 - 0.50 * smoothstep(0.33, 0.50, r));
    float streak = noise(vec3(dir * 2.6 + 0.5, p.x * 0.25 - time * 4.0));            // along the axis only
    float fine = noise(vec3(dir * 5.3 + 0.2, p.x * 0.5 - time * 7.0));
    float flicker = 1.0 + 0.030 * sin(time * 47.1239) + 0.022 * sin(time * 73.8274);
    float heat = ring * mix(1.0, 0.72 + 0.28 * sheet, deep * smoothstep(0.08, 0.16, r));
    return heat * (0.56 + 0.42 * streak + 0.34 * fine) * flicker;
}

void main() {
    // The engine sends its state through the emission of the material (AfterBurner.xml), so every aircraft has its own.
    // reheat-glow: 0.32 = full dry thrust, 1 = full afterburner; the power turns stovl.nas's 0.7 back into the stage
    float level = gl_FrontMaterial.emission.r;
    float stage = pow(clamp((level - 0.32) / 0.68, 0.0, 1.0), 1.43);
    float time = fract(osg_SimulationTime * 0.125) * 8.0;          // starts again where the noise repeats
    vec3 d = normalize(pos - eye);
    float day = clamp(dot(gl_LightSource[0].diffuse.rgb, vec3(0.333)) * 1.1, 0.0, 1.0);

    if (inside > 0.5) {
        // Look back from the far wall towards the camera through a few layers of fire: this gives it depth.
        vec3 c = vec3(0.0);
        float left = 1.0;                                            // what still shows of the layers behind
        float back = min(length(pos - eye) * 0.9, 0.80 / max(abs(d.x), 0.35));
        for (int i = 0; i < 5; i++) {
            vec3 p = pos - d * back * (1.0 - float(i) / 4.0);        // nearest layer first
            float r = length(p.yz);
            if (r > 0.505 || p.x > 0.0) continue;
            float deep = clamp(-p.x / 1.10, 0.0, 1.0);               // 1 at the flame holder, 0 at the exit
            float heat = burner(p, r, time, deep) * mix(0.42, 1.0, smoothstep(0.25, 0.85, level));
            heat *= mix(0.50, 1.0, smoothstep(0.05, 0.85, deep));    // cooler towards the exit
            heat *= 0.96 + 0.04 * cos(p.x * 57.12) * smoothstep(0.44, 0.49, r);    // rings of cooling holes in the wall, 0.11 m apart
            float a = (i == 4) ? 1.0 : 0.06 + 0.30 * heat * deep;
            vec3 fire = ember(heat * 1.15);
            fire = mix(fire, vec3(0.42, 0.20, 0.22), 0.65 * deep * exp(-r * r * 160.0));    // the tail cone of the turbine, dull violet
            c += left * a * fire;
            left *= 1.0 - a;
        }
        float open = smoothstep(0.0, 0.55, clamp(-pos.x / 1.10, 0.0, 1.0));
        float seen = mix(0.60, 0.98, open) * smoothstep(0.02, 0.50, level);
        gl_FragColor = vec4(c * seen, (1.0 - left) * seen);
        return;
    }

    // plume: walk along the ray through a cylinder of 0.72 m radius
    float A = dot(d.yz, d.yz), B = dot(eye.yz, d.yz), C = dot(eye.yz, eye.yz) - 0.5184;
    float disc = B * B - A * C;
    if (disc <= 0.0) discard;
    float q = sqrt(disc), t0 = (-B - q) / max(A, 1e-6), t1 = (-B + q) / max(A, 1e-6);
    float ix = 1.0 / (abs(d.x) < 1e-5 ? 1e-5 : d.x);
    float ta = (0.0 - eye.x) * ix, tb = (9.0 - eye.x) * ix;
    t0 = max(max(t0, min(ta, tb)), 0.0);
    t1 = min(t1, max(ta, tb));
    if (t1 <= t0) discard;

    const int STEPS = 22;
    float span = (t1 - t0) / float(STEPS);
    float jitter = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float len = 3.2 + 4.6 * stage;
    vec3 sum = vec3(0.0);
    for (int i = 0; i < STEPS; i++) {
        vec3 p = eye + d * (t0 + (float(i) + jitter) * span);
        float x = p.x, u = x / len;
        if (u >= 1.0) continue;
        float n = noise(vec3(p.yz * 0.55 + 0.5, x * 0.125 - time * 1.5));
        float r = length(p.yz) * (1.0 + 0.35 * (n - 0.5) * (0.3 + u));
        // the jet swells and narrows between the shocks, 1.15 m apart
        float phase = fract(x / 1.15);
        float shocks = exp(-x * 0.30);
        float wide = mix(0.43, 0.24, u) * (1.0 + 0.10 * shocks * sin(6.2832 * phase));
        float jet = exp(-pow(r / wide, 4.0)) * (1.0 - u) * (1.0 - u) * smoothstep(0.0, 0.05, x);
        float knot = exp(-pow((phase - 0.55) / 0.26, 2.0)) * exp(-pow(r / (wide * 0.58), 2.0)) * shocks * smoothstep(0.3, 0.7, x);
        float rim = exp(-pow((r - wide * 0.95) / 0.07, 2.0)) * exp(-x * 1.1);
        sum += vec3(1.0, 0.40, 0.11) * jet * (0.55 + 0.7 * n) + vec3(1.0, 0.78, 0.48) * knot * 1.7 + vec3(0.30, 0.34, 1.0) * rim * mix(0.45, 0.12, day);
    }
    sum *= span * mix(1.75, 0.85, day) * (0.55 + 0.45 * stage) * smoothstep(0.0, 0.40, stage);
    sum *= mix(1.0, 0.55, smoothstep(0.80, 1.0, abs(d.x)));         // along the axis the fire in the duct shows through
    vec3 c = 1.0 - exp(-sum);
    float glow = max(c.r, max(c.g, c.b));
    if (glow < 0.004) discard;
    // by day the flame also hides a part of the bright sky, otherwise it would only bleach it
    gl_FragColor = vec4(c, glow * mix(0.15, 0.62, day));
}
