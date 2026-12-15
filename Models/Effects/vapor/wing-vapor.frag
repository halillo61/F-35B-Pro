#version 120

uniform sampler2D noiseTex;
uniform float osg_SimulationTime;
uniform float intensity;
uniform float airspeed;
uniform float layer;

varying vec2 uv;
varying vec3 vN;
varying vec3 vV;
varying float dist;

void main() {
    if (intensity < 0.004) discard;

    float speed = max(airspeed, 80.0) * 0.015;
    float t = osg_SimulationTime * speed;

    // Smooth aerodynamic envelope (soft feathered leading, trailing, root, and tip edges)
    float front = smoothstep(0.03, 0.30, uv.x);
    // Keep condensation concentrated over the forward wing/LEX region instead
    // of letting high intensity spread a uniform sheet across most of the wing.
    float back  = 1.0 - smoothstep(0.42 + 0.08 * intensity, 0.72 + 0.08 * intensity, uv.x);
    float root  = smoothstep(0.02, 0.18, uv.y);
    float tip   = 1.0 - smoothstep(0.70, 0.98, uv.y);
    float mask  = front * back * root * tip;
    mask *= (1.0 - 0.16 * layer);

    // Anisotropic noise stretches turbulence into chordwise filaments instead
    // of rounded cloud puffs; finer layers gently break up their edges.
    vec2 uv1 = vec2(uv.x * 0.72 - t * 0.78, uv.y * 7.0 + layer * 0.19);
    vec2 uv2 = vec2(uv.x * 2.1 - t * 1.25, uv.y * 14.0 - layer * 0.17);
    float n1 = texture2D(noiseTex, uv1).r;
    float n2 = texture2D(noiseTex, uv2).g;
    float s  = texture2D(noiseTex, vec2(uv.x * 0.38 - t * 1.55, uv.y * 22.0 + layer * 0.11)).b;

    float turb = n1 * 0.62 + n2 * 0.27 + s * 0.11;

    // Airy, natural over-wing condensation sheet (shows subtle wing silhouette underneath)
    float cloud = smoothstep(0.26, 0.86, turb * mask);

    // Soften grazing view angles so stacked shells never show paper edges
    float ndv = abs(dot(normalize(vN + vec3(0.0, 0.0, 0.0001)), normalize(vV + vec3(0.0, 0.0, 0.0001))));
    float grazing = smoothstep(0.05, 0.36, ndv);

    // Preserve visibility at low intensity while keeping the reduced, translucent ceiling.
    float inten = sqrt(max(intensity, 0.0));
    float alpha = cloud * inten * grazing * (0.21 - 0.08 * layer);
    alpha *= 1.0 - smoothstep(1400.0, 2400.0, dist);
    if (alpha < 0.003) discard;

    // Daylight-safe sunlit condensation white + NaN-free Mie forward scatter
    vec3 lp = gl_LightSource[0].position.xyz;
    vec3 L = (dot(lp, lp) > 0.0001) ? normalize(lp) : vec3(0.0, 0.0, 1.0);
    float m = max(dot(-normalize(vV + vec3(0.0, 0.0, 0.0001)), L), 0.0);
    float mie = (m * m) * (m * m) * 0.10;
    vec3 sun = clamp(gl_LightSource[0].ambient.rgb + gl_LightSource[0].diffuse.rgb,
                     vec3(0.55), vec3(1.0));
    vec3 col = clamp(sun * vec3(0.88, 0.92, 0.98) + vec3(mie), vec3(0.0), vec3(1.0));

    gl_FragColor = vec4(col, alpha);
}
