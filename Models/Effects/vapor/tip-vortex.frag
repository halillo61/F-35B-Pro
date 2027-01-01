#version 120

uniform sampler2D noiseTex;
uniform float osg_SimulationTime;
uniform float intensity;

varying vec2 uv;
varying vec3 vN;
varying vec3 vV;
varying float dist;

void main() {
    if (intensity < 0.004) discard;

    float u = uv.x;
    float v = uv.y;

    // Fixed speed: with the airspeed in this product every small change of speed would throw the whole pattern about.
    // Starts again where the noise repeats (1.35, 0.65 and 2.10 times 20 are whole numbers)
    float t = fract(osg_SimulationTime * 0.36) * 20.0;

    // Continuous silky helical condensation flow; becomes airier and wispier toward the tail
    vec2 uv1 = vec2(u * 2.2 - t * 1.35, v + u * 3.5 - t * 0.65);
    vec2 uv2 = vec2(u * 4.5 - t * 2.10, v * 2.0 + u * 2.0);
    float n1 = texture2D(noiseTex, uv1).r;
    float n2 = texture2D(noiseTex, uv2).b;
    float noise = n1 * 0.62 + n2 * 0.38;
    float wisps = mix(mix(0.68, 0.22, u), 1.0, noise);

    // Soft misty core (razor-thin at wingtip, dissolving softly without harsh wire edge)
    float ndv = abs(dot(normalize(vN + vec3(0.0, 0.0, 0.0001)), normalize(vV + vec3(0.0, 0.0, 0.0001))));
    float core = (ndv * ndv) * sqrt(max(ndv, 0.0));

    // Smooth birth right at wingtip & long natural parabolic fade-out
    float head = smoothstep(0.00, 0.05, u);
    float tail = 1.0 - smoothstep(0.14 + 0.44 * intensity, 0.98, u);
    tail = tail * tail;

    // Keep the tip trail readable while letting the wing and background show through.
    float alpha = core * head * tail * wisps * intensity * 0.34;
    alpha *= 1.0 - smoothstep(1200.0, 2200.0, dist);
    if (alpha < 0.003) discard;

    // Sunlit white condensation mist (NaN-free)
    vec3 lp = gl_LightSource[0].position.xyz;
    vec3 L = (dot(lp, lp) > 0.0001) ? normalize(lp) : vec3(0.0, 0.0, 1.0);
    float m = max(dot(-normalize(vV + vec3(0.0, 0.0, 0.0001)), L), 0.0);
    float mie = (m * m) * (m * m) * 0.18;
    vec3 sun = clamp(gl_LightSource[0].ambient.rgb + gl_LightSource[0].diffuse.rgb, vec3(0.0), vec3(1.0));    // dark at night
    vec3 col = clamp(sun * (vec3(0.96, 0.98, 1.0) + vec3(mie)), vec3(0.0), vec3(1.0));

    gl_FragColor = vec4(col, alpha);
}
