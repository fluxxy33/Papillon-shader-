// Diffusion atmosphérique (Rayleigh + Mie + ozone), simple diffusion,
// calculée par raymarching. Fournit aussi les couleurs de lumière.
#ifndef ATMOSPHERE_GLSL
#define ATMOSPHERE_GLSL
#include "/lib/common.glsl"

const float earthR = 6360e3;
const float atmoR  = 6420e3;
const vec3 betaR  = vec3(5.802e-6, 13.558e-6, 33.1e-6);
const vec3 betaMs = vec3(3.996e-6) * 0.55; // moins de Mie : horizon bleu, pas laiteux
const vec3 betaMe = vec3(4.440e-6) * 0.55;
const vec3 betaOz = vec3(0.650e-6, 1.881e-6, 0.085e-6) * 2.2; // ozone renforcé : zénith mauve au couchant

const float SKY_ILLUM  = 18.0;
const float MOON_RATIO = 0.0045;

vec3 sunDirWorld()  { return normalize(mat3(gbufferModelViewInverse) * sunPosition); }
vec3 moonDirWorld() { return normalize(mat3(gbufferModelViewInverse) * moonPosition); }

vec2 raySphere(vec3 ro, vec3 rd, float r) {
    float b = dot(ro, rd);
    float c = dot(ro, ro) - r * r;
    float d = b * b - c;
    if (d < 0.0) return vec2(-1.0);
    d = sqrt(d);
    return vec2(-b - d, -b + d);
}

vec3 atmoDensity(float h) {
    h = max(h, 0.0);
    return vec3(exp(-h / 8000.0), exp(-h / 1200.0), max(0.0, 1.0 - abs(h - 25000.0) / 15000.0));
}
vec3 atmoExtinction(vec3 od) { return betaR * od.x + betaMe * od.y + betaOz * od.z; }

vec3 transmittanceToTop(vec3 pos, vec3 dir) {
    float t = raySphere(pos, dir, atmoR).y;
    float dt = t / 6.0;
    vec3 od = vec3(0.0);
    for (int i = 0; i < 6; i++) {
        vec3 p = pos + dir * ((float(i) + 0.5) * dt);
        od += atmoDensity(length(p) - earthR);
    }
    float h = length(pos);
    float mu = dot(pos / h, dir);
    float horizonMu = -sqrt(max(0.0, 1.0 - sqr(earthR / h)));
    float vis = smoothstep(horizonMu - 0.012, horizonMu + 0.012, mu);
    return exp(-atmoExtinction(od * dt)) * vis;
}

const vec3 ATMO_ORIGIN = vec3(0.0, earthR + 300.0, 0.0);

vec3 atmosphereScatter(vec3 dir, vec3 sunDir, vec3 moonDir, const int steps) {
    // sous l'horizon : on prolonge la couleur de l'horizon
    vec3 d = dir;
    if (d.y < 0.0) {
        vec2 h = d.xz;
        float l = length(h);
        h = l > 1e-4 ? h / l : vec2(1.0, 0.0);
        d = vec3(h.x, 0.0, h.y);
    }
    // horizon relevé de quelques degrés : trajet optique moins long, l'horizon
    // reste bleu au lieu de blanchir (le voile vient ensuite de la brume)
    d = normalize(vec3(d.x, max(d.y, 0.06), d.z));
    vec3 ro = ATMO_ORIGIN;
    float tmax = raySphere(ro, d, atmoR).y;

    vec3 sumRs = vec3(0.0), sumMs = vec3(0.0);
    vec3 sumRm = vec3(0.0), sumMm = vec3(0.0);
    vec3 odView = vec3(0.0);
    float prevT = 0.0;
    for (int i = 0; i < steps; i++) {
        float tt = (float(i) + 1.0) / float(steps);
        float t = tmax * tt * tt;
        float dt = t - prevT;
        vec3 p = ro + d * (prevT + dt * 0.5);
        prevT = t;
        vec3 dens = atmoDensity(length(p) - earthR);
        odView += dens * dt;
        vec3 tv = exp(-atmoExtinction(odView));
        vec3 ts = transmittanceToTop(p, sunDir);
        vec3 tm = transmittanceToTop(p, moonDir);
        sumRs += dens.x * dt * tv * ts;
        sumMs += dens.y * dt * tv * ts;
        sumRm += dens.x * dt * tv * tm;
        sumMm += dens.y * dt * tv * tm;
    }
    float muS = dot(d, sunDir);
    float muM = dot(d, moonDir);
    vec3 sun  = betaR * sumRs * phaseRayleigh(muS) + betaMs * sumMs * phaseHG(muS, 0.76);
    vec3 moon = betaR * sumRm * phaseRayleigh(muM) + betaMs * sumMm * phaseHG(muM, 0.76);
    // diffusion multiple (approximation) : un peu de lumière isotrope
    sun  += betaR * sumRs * 0.03 + betaMs * sumMs * 0.02;
    moon += betaR * sumRm * 0.03;
    vec3 col = SKY_ILLUM * (sun + moon * MOON_RATIO * vec3(0.8, 0.9, 1.15));

    // pluie : ciel gris et sombre
    col = mix(col, vec3(luma(col)) * vec3(0.85, 0.9, 1.0) * 0.55, rainStrength * 0.85);
    // sous l'horizon : un peu plus sombre
    col *= mix(1.0, 0.45, smoothstep(0.0, -0.4, dir.y));
    return col;
}

// Lumière directe du soleil / de la lune arrivant au sol
vec3 sunDirectColor(vec3 sunDir) {
    return transmittanceToTop(ATMO_ORIGIN, sunDir) * vec3(1.0, 0.96, 0.92) * 3.4 * SUN_INTENSITY;
}
vec3 moonDirectColor(vec3 moonDir) {
    return transmittanceToTop(ATMO_ORIGIN, moonDir) * vec3(0.58, 0.76, 1.3) * 3.4 * MOON_RATIO * 6.0 * SUN_INTENSITY;
}

// Couleurs utilisées par tout le pipeline. A appeler dans les vertex shaders
// (peu de sommets) pour éviter le coût du raymarching par pixel.
void computeLightColors(out vec3 lightCol, out vec3 skyAmbient) {
#if defined NETHER
    lightCol = vec3(0.0);
    skyAmbient = toLinear(fogColor) * 0.9 + vec3(0.04, 0.02, 0.015);
#elif defined END
    lightCol = vec3(0.0);
    skyAmbient = vec3(0.10, 0.07, 0.16);
#else
    vec3 sunDir = sunDirWorld();
    vec3 moonDir = moonDirWorld();
    vec3 clearCol = sunDir.y > 0.0 ? sunDirectColor(sunDir) : moonDirectColor(moonDir);
    lightCol = clearCol * (1.0 - rainStrength * 0.92);

    vec3 up  = atmosphereScatter(vec3(0.0, 1.0, 0.0), sunDir, moonDir, 8);
    vec3 hs  = atmosphereScatter(normalize(vec3(sunDir.x, 0.3, sunDir.z)), sunDir, moonDir, 8);
    vec3 ha  = atmosphereScatter(normalize(vec3(-sunDir.x, 0.3, -sunDir.z)), sunDir, moonDir, 8);
    skyAmbient = (up * 0.5 + hs * 0.25 + ha * 0.25) * PI * 0.5 * SKY_LIGHT_INTENSITY;
    skyAmbient = mix(skyAmbient, vec3(luma(skyAmbient)), 0.5); // ombres légèrement bleutées, murs gris neutres
    // nuit : la lune éclaire aussi le ciel (sol lisible, gris-bleu)
    // (orage : la lune diffuse encore à travers les nuages, sinon nuit d'orage noire)
    if (sunDir.y <= 0.0) skyAmbient += clearCol * (1.0 - rainStrength * 0.2) * vec3(0.7, 0.85, 1.3) * 0.35; // clair de lune bleuté
    skyAmbient += vec3(0.010, 0.012, 0.02) * 0.15; // lueur nocturne minimale
#endif
}

// Ciel bon marché (pour le brouillard), à partir de couleurs précalculées
vec3 cheapSky(vec3 dirWorld, vec3 horizonSun, vec3 horizonAnti, vec3 zenith) {
    vec3 sunDir = sunDirWorld();
    vec2 sh = sunDir.xz;
    float az = length(sh) > 1e-4 ? dot(normalize(dirWorld.xz + 1e-6), normalize(sh)) * 0.5 + 0.5 : 0.5;
    vec3 hor = mix(horizonAnti, horizonSun, az * az);
    return mix(hor, zenith, smoothstep(0.0, 0.6, dirWorld.y));
}

#endif
