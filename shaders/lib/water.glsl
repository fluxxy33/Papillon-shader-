// Vagues procédurales de l'eau
#ifndef WATER_GLSL
#define WATER_GLSL
#include "/lib/noise.glsl"

// Train de vagues à crête pointue : exp(sin - 1) donne des crêtes fines et des creux
// larges (allure de houle), plutôt qu'un sinus symétrique et mou
float sharpWave(vec2 p, vec2 dir, float freq, float speed, float t) {
    float x = dot(p, dir) * freq + t * speed;
    return exp(sin(x) - 1.0);
}

float waterHeightAt(vec2 p, float time) {
    float t = time * WAVE_SPEED;
    float h = 0.0;
    // houle : plusieurs trains directionnels, longueurs d'onde de ~7 à ~1,5 bloc
    h += sharpWave(p, vec2( 0.86,  0.51), 0.85, 1.35, t) * 0.34;
    h += sharpWave(p, vec2( 0.31,  0.95), 1.30, 1.70, t) * 0.22;
    h += sharpWave(p, vec2( 0.97, -0.24), 1.90, 2.15, t) * 0.14;
    h += sharpWave(p, vec2(-0.55,  0.83), 2.80, 2.70, t) * 0.09;
    h += sharpWave(p, vec2( 0.68,  0.73), 4.10, 3.40, t) * 0.05;
    // vaguelettes irrégulières (casse la régularité des trains)
    vec2 q = p * 0.42;
    h += valueNoise(q + vec2(t * 0.45, t * 0.25)) * 0.30;
    q = ROT_OCT * q * 2.1;
    h += valueNoise(q - vec2(t * 0.6, -t * 0.35)) * 0.16;
    q = ROT_OCT * q * 2.2;
    h += valueNoise(q + vec2(-t * 0.9, t * 0.7)) * 0.08;
    q = ROT_OCT * q * 2.3;
    h += valueNoise(q + vec2(t * 1.3, t * 1.1)) * 0.04;
    return h * 0.24 * WAVE_HEIGHT;
}

float waterHeight(vec2 p) {
    float h = waterHeightAt(p, frameTimeCounter);
    float b = timeWrapBlend();
    if (b > 0.0) h = mix(h, waterHeightAt(p, frameTimeCounter - TIME_WRAP), b);
    return h;
}

// normale monde de la surface
vec3 waterNormal(vec2 p) {
    const float e = 0.06;
    p = wrapWorld(p);
    float h0 = waterHeight(p);
    float hx = waterHeight(p + vec2(e, 0.0));
    float hz = waterHeight(p + vec2(0.0, e));
    return normalize(vec3(-(hx - h0) / e, 1.0, -(hz - h0) / e));
}

// ronds de pluie : anneaux qui s'étendent (perturbation de la normale en xz)
vec2 rainRipples(vec2 p) {
    p = wrapWorld(p);
    vec2 n = vec2(0.0);
    for (int i = 0; i < 3; i++) {
        vec2 q = p * (1.3 + float(i) * 0.55) + float(i) * 3.71;
        vec2 c = floor(q);
        vec2 f = fract(q);
        vec2 cm = mod(c, 289.0);
        float h = hash12(cm + float(i) * 7.13);
        vec2 center = 0.25 + 0.5 * vec2(hash12(cm + 1.7), hash12(cm + 5.3));
        float t = fract(frameTimeCounter * 0.85 + h);
        vec2 d = f - center;
        float r = length(d);
        float w = r - t * 0.42;
        float ring = sin(w * 60.0) * exp(-w * w * 500.0) * sqr(1.0 - t);
        n += d / max(r, 1e-3) * ring;
    }
    return n;
}

// caustiques via le laplacien de la hauteur (focalisation de la lumière)
float waterCaustics(vec2 p) {
    const float e = 0.12;
    p = wrapWorld(p);
    float h0 = waterHeight(p);
    float lap = waterHeight(p + vec2(e, 0.0)) + waterHeight(p - vec2(e, 0.0))
              + waterHeight(p + vec2(0.0, e)) + waterHeight(p - vec2(0.0, e)) - 4.0 * h0;
    lap /= e * e;
    return clamp(1.0 + lap * 0.9, 0.15, 3.0);
}
#endif
