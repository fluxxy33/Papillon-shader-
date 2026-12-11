// Rendu du ciel : table atmosphérique, disque solaire, étoiles, ciel de l'End
#ifndef SKY_GLSL
#define SKY_GLSL
#include "/lib/skydata.glsl"
#include "/lib/noise.glsl"

// Repère céleste fixe (les étoiles tournent avec le soleil)
vec3 celestialCoord(vec3 d) {
    vec3 s = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float spr = radians(sunPathRotation);
    vec3 A = normalize(vec3(0.0, sin(spr), cos(spr)));
    vec3 e1 = normalize(s - A * dot(s, A));
    vec3 e2 = cross(A, e1);
    return vec3(dot(d, e1), dot(d, e2), dot(d, A));
}

float starField(vec3 d) {
    const float scale = 220.0;
    vec3 p = d * scale;
    vec3 cell = floor(p);
    float h = hash13(cell + 17.0);
    if (h < 0.9965) return 0.0;
    vec3 jitter = vec3(hash13(cell + 1.7), hash13(cell + 5.3), hash13(cell + 9.1)) * 0.6 + 0.2;
    float dist = length(fract(p) - jitter);
    float px = scale * 1.6 / viewHeight;
    float star = smoothstep(px + 0.08, 0.0, dist);
    float bright = (h - 0.9965) / 0.0035;
    float twinkle = 0.75 + 0.25 * sin(frameTimeCounter * (2.0 + bright * 3.0) + h * 400.0);
    return star * (0.25 + bright * bright * 1.5) * twinkle;
}

vec3 starColor(vec3 d) {
    float t = hash13(floor(d * 220.0) + 3.0);
    return mix(vec3(1.0, 0.75, 0.55), vec3(0.65, 0.8, 1.0), t);
}

vec3 endSky(vec3 d) {
    vec3 col = mix(vec3(0.018, 0.010, 0.030), vec3(0.060, 0.035, 0.085), saturate(d.y * 0.5 + 0.5));
    vec2 p = d.xz / (abs(d.y) + 0.6) * 2.0;
    float n = valueNoise(p * 2.0 + mod(frameTimeCounter, TIME_WRAP) * 0.01);
    float b = timeWrapBlend();
    if (b > 0.0) n = mix(n, valueNoise(p * 2.0 + (frameTimeCounter - TIME_WRAP) * 0.01), b);
    n = n * 0.6 + valueNoise(p * 5.1) * 0.4;
    col += vec3(0.10, 0.04, 0.16) * pow(n, 3.0) * 0.6;
#ifdef STARS
    col += starField(d) * starColor(d) * 0.35;
#endif
    return col;
}

// Ciel complet SANS nuages (les nuages sont ajoutés par l'appelant)
vec3 renderSkyBase(vec3 dirW) {
#if defined NETHER
    return toLinear(fogColor) * 0.6;
#elif defined END
    return endSky(dirW);
#else
    vec3 col = skyFromLut(dirW);
    vec3 sunDir = normalize(mat3(gbufferModelViewInverse) * sunPosition);
    float cosA = dot(dirW, sunDir);
    const float r = 0.0095;
    float disk = smoothstep(cos(r * 1.2), cos(r * 0.8), cosA);
    // halo brumeux autour du soleil bas (diffusion de Mie dans l'air chargé)
    float lowSun = (1.0 - smoothstep(0.0, 0.35, sunDir.y)) * smoothstep(-0.06, 0.02, sunDir.y);
    col += sunDiskColor() * phaseHG(cosA, 0.88) * 0.05 * lowSun * (1.0 - rainStrength);
    if (disk > 0.0) {
        float limb = sqrt(saturate(1.0 - sqr(acos(clamp(cosA, -1.0, 1.0)) / r)));
        col += sunDiskColor() * disk * (0.45 + 0.55 * limb) * 90.0 * (1.0 - rainStrength);
    }
#ifdef STARS
    float night = smoothstep(0.05, -0.2, sunDir.y) * (1.0 - rainStrength);
    if (night > 0.0 && dirW.y > -0.05) {
        vec3 c = celestialCoord(dirW);
        col += starField(c) * starColor(c) * night * 0.03 * smoothstep(-0.05, 0.15, dirW.y);
    }
#endif
    return col;
#endif
}
#endif
