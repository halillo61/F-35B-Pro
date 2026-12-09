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
    float back  = 1.0 - smoothstep(0.54 + 0.26 * intensity, 0.99, uv.x);
    float root  = smoothstep(0.02, 0.18, uv.y);
    float tip   = 1.0 - smoothstep(0.70, 0.98, uv.y);
    float mask  = front * back * root * tip;
    mask *= (1.0 - 0.16 * layer);

    // Dual-layer chordwise flowing cloud noise + fine aerodynamic streaks
    vec2 uv1 = vec2(uv.x * 1.4 - t * 0.90, uv.y * 1.8 + layer * 0.37);
    vec2 uv2 = vec2(uv.x * 2.8 - t * 1.55, uv.y * 3.0 - layer * 0.23);
    float n1 = texture2D(noiseTex, uv1).r;
    float n2 = texture2D(noiseTex, uv2).g;
    float s  = texture2D(noiseTex, vec2(uv.x * 0.7 - t * 1.90, uv.y * 2.6 + layer * 0.19)).b;

    float turb = mix(n1 * 0.58 + n2 * 0.42, s, 0.34);

    // Airy, natural over-wing condensation sheet (shows subtle wing silhouette underneath)
    float cloud = smoothstep(0.18 - 0.08 * intensity, 0.72, turb * mask);

    // Soften grazing view angles so stacked shells never show paper edges
    float ndv = abs(dot(normalize(vN + vec3(0.0, 0.0, 0.0001)), normalize(vV + vec3(0.0, 0.0, 0.0001))));
    float grazing = smoothstep(0.05, 0.36, ndv);

    float inten = sqrt(max(intensity, 0.0));
    float alpha = cloud * inten * grazing * (0.48 - 0.12 * layer);
    alpha *= 1.0 - smoothstep(1400.0, 2400.0, dist);
    if (alpha < 0.003) discard;

    // Daylight-safe sunlit condensation white + NaN-free Mie forward scatter
    vec3 lp = gl_LightSource[0].position.xyz;
    vec3 L = (dot(lp, lp) > 0.0001) ? normalize(lp) : vec3(0.0, 0.0, 1.0);
    float m = max(dot(-normalize(vV + vec3(0.0, 0.0, 0.0001)), L), 0.0);
    float mie = (m * m) * (m * m) * 0.20;
    vec3 sun = clamp(gl_LightSource[0].ambient.rgb + gl_LightSource[0].diffuse.rgb,
                     vec3(0.55), vec3(1.0));
    vec3 col = clamp(sun * vec3(0.96, 0.98, 1.0) + vec3(mie), vec3(0.0), vec3(1.0));

    gl_FragColor = vec4(col, alpha);
}
