#ifndef NOISE_GLSL
#define NOISE_GLSL
#include "/lib/common.glsl"

// Bruit de valeur procédural, sans texture (périodique sur 289 unités)
float latticeHash(vec2 i) {
    i = mod(i, 289.0);
    return hash12(i + 0.5);
}
float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = latticeHash(i);
    float b = latticeHash(i + vec2(1.0, 0.0));
    float c = latticeHash(i + vec2(0.0, 1.0));
    float d = latticeHash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
const mat2 ROT_OCT = mat2(0.80, 0.60, -0.60, 0.80);

#endif
