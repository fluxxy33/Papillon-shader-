// Vagues procédurales de l'eau
#ifndef WATER_GLSL
#define WATER_GLSL
#include "/lib/noise.glsl"

// Somme de vagues directionnelles à crêtes fines : profil exp(sin(x) - 1)
// (creux larges, crêtes pointues), dispersion des eaux profondes (w = sqrt(k)),
// directions tournées de l'angle d'or et léger entraînement des crêtes les unes
// par les autres. Renvoie (hauteur 0..1, dérivées d/dx, d/dz).
vec3 waterWavesAt(vec2 p, float time, const int iters) {
    float t = time * WAVE_SPEED;
    float freq = 0.32, amp = 1.0, ang = 0.6;
    float h = 0.0, sumA = 0.0;
    vec2 grad = vec2(0.0);
    for (int i = 0; i < iters; i++) {
        vec2 d = vec2(cos(ang), sin(ang));
        float x = dot(d, p) * freq + t * sqrt(freq) * 2.2;
        float w = exp(sin(x) - 1.0);
        float dw = w * cos(x);
        h += w * amp;
        grad += d * (freq * dw * amp);
        p -= d * dw * amp * 0.35;   // les grandes vagues entraînent les petites
        sumA += amp;
        amp *= 0.78; freq *= 1.24; ang += 2.39996;
    }
    return vec3(h, grad) / sumA;
}

vec3 waterWaves(vec2 p, const int iters) {
    vec3 w = waterWavesAt(p, frameTimeCounter, iters);
    float b = timeWrapBlend();
    if (b > 0.0) w = mix(w, waterWavesAt(p, frameTimeCounter - TIME_WRAP, iters), b);
    return w;
}

const float WAVE_SCALE = 0.42; // hauteur crête-creux en blocs (x WAVE_HEIGHT)

float waterHeight(vec2 p) { return waterWaves(p, 8).x * WAVE_SCALE * WAVE_HEIGHT; }

// normale monde de la surface (dérivées analytiques), .w = hauteur 0..1 (crêtes)
vec4 waterNormalH(vec2 p, float dist) {
    vec2 pw = wrapWorld(p);
    // au loin les octaves fines sont sous le pixel (et la normale y est aplanie) : 8 au lieu de 14
    vec3 w = dist < 48.0 ? waterWaves(pw, 14) : waterWaves(pw, 8);
    if (dist > 32.0 && dist < 48.0) w = mix(w, waterWaves(pw, 8), (dist - 32.0) / 16.0);
    vec2 g = w.yz * WAVE_SCALE * WAVE_HEIGHT * 1.8; // relief des normales accentué
    // vaguelettes fines (reflets brisés même sur l'eau calme d'un bassin)
    vec3 r = waterWaves(pw * 2.7 + vec2(13.1, 7.3), 5);
    g += r.yz * 2.7 * WAVE_SCALE * WAVE_HEIGHT * 0.3;
    return vec4(normalize(vec3(-g.x, 1.0, -g.y)), w.x);
}
vec3 waterNormal(vec2 p) { return waterNormalH(p, 0.0).xyz; }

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

// caustiques : les crêtes (laplacien négatif) agissent comme des lentilles
// convergentes et dessinent un réseau de lignes lumineuses. Motif échantillonné
// 1,8x plus serré que la surface pour des cellules de 2 à 3 blocs.
float waterCaustics(vec2 p) {
    const float e = 0.12;
    const float k = 1.8;
    p = wrapWorld(p) * k;
    float h0 = waterHeight(p);
    float lap = waterHeight(p + vec2(e, 0.0)) + waterHeight(p - vec2(e, 0.0))
              + waterHeight(p + vec2(0.0, e)) + waterHeight(p - vec2(0.0, e)) - 4.0 * h0;
    lap *= k * k / (e * e); // laplacien en coordonnées monde
    // contraste fort : cellules sombres (~0,25), lignes vives (moyenne ~0,75)
    float c = clamp(1.0 - lap * 3.0, 0.15, 2.4);
    return min(c * c * c * 0.5 + 0.1, 4.0);
}
#endif
