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

    float speed = max(airspeed, 80.0) * 0.015;
    float t = osg_SimulationTime * speed;

    // Helical vortex core twist
    vec2 uvh = vec2(uv.x * 1.3 - t * 1.15, uv.y + uv.x * 2.5 - t * 0.55);
    float n1 = texture2D(noiseTex, uvh).r;
    float st = texture2D(noiseTex, vec2(uv.x * 2.2 - t * 1.85, uv.y * 2.0 + uv.x * 1.6)).b;

    // Soft volumetric tube core (fades cleanly at silhouette edges)
    float core = pow(abs(dot(normalize(vN), normalize(vV))), 1.75);

    // Smooth birth at LEX apex & AoA-driven vortex breakdown aft
    float front = smoothstep(0.00, 0.14, uv.x);
    float bd = mix(0.88, 0.42, clamp((aoa - 14.0) / 18.0, 0.0, 1.0));
    float aft = 1.0 - smoothstep(bd * 0.65, min(bd + 0.18, 1.0), uv.x);

    float density = mix(n1, st, 0.45);
    float alpha = core * front * aft * smoothstep(0.18, 0.72, density) * pow(intensity, 0.75) * 0.62;
    alpha *= 1.0 - smoothstep(1400.0, 2400.0, dist);
    if (alpha < 0.003) discard;

    vec3 L = normalize(gl_LightSource[0].position.xyz);
    float mie = pow(max(dot(-normalize(vV), L), 0.0), 4.0) * 0.22;
    vec3 sun = clamp(gl_LightSource[0].ambient.rgb + gl_LightSource[0].diffuse.rgb,
                     vec3(0.42), vec3(1.0));
    vec3 col = clamp(sun * vec3(0.95, 0.97, 1.0) + vec3(mie), vec3(0.0), vec3(1.0));

    gl_FragColor = vec4(col, alpha);
}
