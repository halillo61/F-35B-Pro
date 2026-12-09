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

    float speed = max(airspeed, 80.0) * 0.014;
    float t = osg_SimulationTime * speed;

    // Smooth aerodynamic envelope (zero hard edges)
    float front = smoothstep(0.00, 0.22, uv.x);
    float back  = 1.0 - smoothstep(0.48 + 0.28 * intensity, 0.98, uv.x);
    float root  = smoothstep(0.00, 0.14, uv.y);
    float tip   = 1.0 - smoothstep(0.76, 0.99, uv.y);
    float mask  = front * back * root * tip;

    // Upper layers are narrower and softer
    mask *= (1.0 - 0.22 * layer);

    // Dual-layer chordwise flowing cloud noise + streaks
    vec2 uv1 = vec2(uv.x * 1.4 - t * 0.85, uv.y * 1.8 + layer * 0.37);
    vec2 uv2 = vec2(uv.x * 2.8 - t * 1.45, uv.y * 3.2 - layer * 0.23);
    float n1 = texture2D(noiseTex, uv1).r;
    float n2 = texture2D(noiseTex, uv2).g;
    float s  = texture2D(noiseTex, vec2(uv.x * 0.7 - t * 1.75, uv.y * 2.6 + layer * 0.19)).b;

    float turb = mix(n1 * 0.60 + n2 * 0.40, s, 0.32);

    // Thresholded wispy condensation cloud
    float cloud = smoothstep(0.28 - 0.18 * intensity, 0.82, turb * mask);

    // Soften grazing view angles so stacked shells never show paper edges
    float ndv = abs(dot(normalize(vN), normalize(vV)));
    float grazing = smoothstep(0.06, 0.42, ndv);

    float alpha = cloud * intensity * grazing * (0.48 - 0.12 * layer);
    alpha *= 1.0 - smoothstep(1400.0, 2400.0, dist);
    if (alpha < 0.003) discard;

    // Daylight-safe sunlit condensation white + subtle Mie forward scatter
    vec3 L = normalize(gl_LightSource[0].position.xyz);
    float mie = pow(max(dot(-normalize(vV), L), 0.0), 4.0) * 0.22;
    vec3 sun = clamp(gl_LightSource[0].ambient.rgb + gl_LightSource[0].diffuse.rgb,
                     vec3(0.42), vec3(1.0));
    vec3 col = clamp(sun * vec3(0.95, 0.97, 1.0) + vec3(mie), vec3(0.0), vec3(1.0));

    // Premultiplied alpha output
    gl_FragColor = vec4(col * alpha, alpha);
}
