// Nuages volumétriques (cumulus) en raymarching
#ifndef CLOUDS_GLSL
#define CLOUDS_GLSL
#include "/lib/noise.glsl"

float cloudCoverage() { return CLOUD_COVERAGE + rainStrength * 0.3; }

vec2 cloudWind(float time) {
    float t = time * CLOUD_SPEED;
    return vec2(t * 2.2, t * 0.7);
}

// densité de base (forme) ; "detail" ajoute l'érosion fine
float cloudDensityAt(vec3 wp, bool detail, float time) {
    float h = (wp.y - CLOUD_HEIGHT) / CLOUD_THICKNESS;
    if (h <= 0.0 || h >= 1.0) return 0.0;
    vec2 p = (wrapWorld(wp.xz) + cloudWind(time)) * 0.0032;
    float base = valueNoise(p) * 0.58
               + valueNoise(ROT_OCT * p * 2.03 + 3.17) * 0.28
               + valueNoise(ROT_OCT * ROT_OCT * p * 4.07 + h * 0.5 - 1.3) * 0.14;
    float cov = cloudCoverage();
    // fond plat, sommets arrondis
    float shape = smoothstep(0.0, 0.14, h) * smoothstep(1.0, 0.55, h);
    float d = (base - (1.0 - cov)) * shape - h * 0.06;
    if (d <= 0.0) return 0.0;
    if (detail) {
        vec2 q = p * 8.3 + vec2(h * 1.7, -h * 1.3) + time * CLOUD_SPEED * 0.004;
        float n = valueNoise(q) * 0.66 + valueNoise(ROT_OCT * q * 2.4) * 0.34;
        d -= n * 0.10 * (1.2 - h * 0.6);
    }
    return saturate(d * 5.0);
}

float cloudDensity(vec3 wp, bool detail) {
    float d = cloudDensityAt(wp, detail, frameTimeCounter);
    float b = timeWrapBlend();
    if (b > 0.0) d = mix(d, cloudDensityAt(wp, detail, frameTimeCounter - TIME_WRAP), b);
    return d;
}

const float CLOUD_SIGMA = 0.055;

vec4 renderClouds(vec3 dirW, vec3 Lw, vec3 lightCol, vec3 skyAmb, float dither, const int steps, float maxDist) {
    vec3 ro = cameraPosition;
    if (abs(dirW.y) < 1e-4) return vec4(0.0, 0.0, 0.0, 1.0);
    float tA = (CLOUD_HEIGHT - ro.y) / dirW.y;
    float tB = (CLOUD_HEIGHT + CLOUD_THICKNESS - ro.y) / dirW.y;
    float tmin = max(min(tA, tB), 0.0);
    float tmax = max(tA, tB);
    if (tmax <= 0.0 || tmin > 12000.0) return vec4(0.0, 0.0, 0.0, 1.0);
    tmax = min(min(tmax, tmin + CLOUD_THICKNESS * 5.0), maxDist);
    if (tmin >= tmax) return vec4(0.0, 0.0, 0.0, 1.0);

    float stepLen = (tmax - tmin) / float(steps);
    float mu = dot(dirW, Lw);
    float phase = mix(phaseHG(mu, 0.75), phaseHG(mu, -0.2), 0.4) + phaseHG(mu, 0.3) * 0.4;
    float ls = CLOUD_THICKNESS * 0.1;

    float T = 1.0;
    vec3 S = vec3(0.0);
    for (int i = 0; i < steps; i++) {
        vec3 p = ro + dirW * (tmin + (float(i) + dither) * stepLen);
        float d = cloudDensity(p, true);
        if (d < 0.004) continue;
        float od = cloudDensity(p + Lw * ls * 0.6, false) * 0.6
                 + cloudDensity(p + Lw * ls * 1.8, false) * 1.2
                 + cloudDensity(p + Lw * ls * 4.0, false) * 2.2;
        od *= ls * CLOUD_SIGMA;
        // approximation de la diffusion multiple (plusieurs octaves de Beer)
        float lightT = exp(-od) + exp(-od * 0.25) * 0.35 + exp(-od * 0.06) * 0.12;
        float powder = 1.0 - exp(-d * 6.0);
        float h = saturate((p.y - CLOUD_HEIGHT) / CLOUD_THICKNESS);
        vec3 lit = lightCol * lightT * (phase * 4.5 + 0.12) * mix(0.55, 1.0, powder)
                 + skyAmb * (0.06 + 0.10 * h);
        float a = exp(-d * CLOUD_SIGMA * stepLen);
        S += T * lit * (1.0 - a);
        T *= a;
        if (T < 0.02) break;
    }
    float fade = exp(-tmin * 0.00016) * smoothstep(0.0, 0.03, abs(dirW.y));
    return vec4(S * fade, mix(1.0, T, fade));
}

// Nuages bon marché (reflets de l'eau) : un seul plan
vec4 renderCloudsCheap(vec3 dirW, vec3 lightCol, vec3 skyAmb) {
    if (dirW.y < 0.01) return vec4(0.0, 0.0, 0.0, 1.0);
    float t = (CLOUD_HEIGHT + CLOUD_THICKNESS * 0.35 - cameraPosition.y) / dirW.y;
    if (t <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
    vec3 p = cameraPosition + dirW * t;
    float d = cloudDensity(p, false);
    float a = 1.0 - exp(-d * CLOUD_SIGMA * CLOUD_THICKNESS * 0.6);
    float fade = exp(-t * 0.00016);
    vec3 col = lightCol * 0.25 + skyAmb * 0.12;
    return vec4(col * a * fade, 1.0 - a * fade);
}

// Ombre des nuages au sol
float cloudShadow(vec3 wp, vec3 Lw) {
    if (Lw.y < 0.05) return 1.0;
    float t = (CLOUD_HEIGHT + CLOUD_THICKNESS * 0.3 - wp.y) / Lw.y;
    if (t <= 0.0) return 1.0;
    vec3 p = wp + Lw * t;
    float d = cloudDensity(p, false) + cloudDensity(p + Lw * CLOUD_THICKNESS * 0.35 / Lw.y, false);
    return mix(1.0, exp(-d * CLOUD_THICKNESS * CLOUD_SIGMA * 0.5), 0.75);
}
#endif
