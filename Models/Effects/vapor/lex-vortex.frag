#version 120

uniform sampler2D noiseTex;
uniform float osg_SimulationTime;
uniform float intensity;
uniform float airspeed;
uniform float aoa;

varying vec2 uv;
varying vec3 vN;
varying vec3 vV;
varying float dist;

void main() {
    if (intensity < 0.004) discard;

    float speed = max(airspeed, 80.0) * 0.016;
    float t = osg_SimulationTime * speed;

    // Helical vortex core twist
    vec2 uvh = vec2(uv.x * 1.3 - t * 1.20, uv.y + uv.x * 2.5 - t * 0.55);
    float n1 = texture2D(noiseTex, uvh).r;
    float st = texture2D(noiseTex, vec2(uv.x * 2.2 - t * 1.90, uv.y * 2.0 + uv.x * 1.6)).b;

    // Soft volumetric tube core (fades cleanly at silhouette edges, NaN-safe)
    float ndv = abs(dot(normalize(vN + vec3(0.0, 0.0, 0.0001)), normalize(vV + vec3(0.0, 0.0, 0.0001))));
    float core = ndv * sqrt(max(ndv, 0.0));

    // Smooth birth at LEX apex & AoA-driven vortex breakdown aft
    float front = smoothstep(0.00, 0.14, uv.x);
    float bd = mix(0.88, 0.45, clamp((aoa - 14.0) / 18.0, 0.0, 1.0));
    float aft = 1.0 - smoothstep(bd * 0.65, min(bd + 0.18, 1.0), uv.x);

    float density = mix(n1, st, 0.45);
    float inten = sqrt(max(intensity, 0.0));
    float alpha = core * front * aft * smoothstep(0.16, 0.68, density) * inten * 0.54;
    alpha *= 1.0 - smoothstep(1400.0, 2400.0, dist);
    if (alpha < 0.003) discard;

    vec3 lp = gl_LightSource[0].position.xyz;
    vec3 L = (dot(lp, lp) > 0.0001) ? normalize(lp) : vec3(0.0, 0.0, 1.0);
    float m = max(dot(-normalize(vV + vec3(0.0, 0.0, 0.0001)), L), 0.0);
    float mie = (m * m) * (m * m) * 0.20;
    vec3 sun = clamp(gl_LightSource[0].ambient.rgb + gl_LightSource[0].diffuse.rgb,
                     vec3(0.55), vec3(1.0));
    vec3 col = clamp(sun * vec3(0.96, 0.98, 1.0) + vec3(mie), vec3(0.0), vec3(1.0));

    gl_FragColor = vec4(col, alpha);
}
