// Nuages volumétriques : cumulus 3D (bruit Perlin-Worley) + couche haute d'altocumulus.
// Forme : carte météo 2D (couverture) x profil de hauteur x bruit 3D érodé.
// Lumière : marche vers le soleil + approximation de la diffusion multiple
// (somme d'octaves atténuées), fonction de phase double, effet "poudre".
#ifndef CLOUDS_GLSL
#define CLOUDS_GLSL
#include "/lib/noise.glsl"

uniform sampler3D cloudShapeTex;   // 64^3 : R Perlin-Worley, GBA Worley fbm
uniform sampler3D cloudDetailTex;  // 32^3 : RGB Worley fbm
uniform sampler2D cloudWeatherTex; // 256^2 : R couverture, G type, B couche haute

const float CLOUD_TOP = CLOUD_HEIGHT + CLOUD_THICKNESS;
const float CLOUD_HIGH = CLOUD_HEIGHT + CLOUD_THICKNESS + 900.0; // couche haute (plane)
const float CLOUD_SIGMA = 0.16; // coefficient d'extinction pour une densité de 1

float cloudCoverage() { return CLOUD_COVERAGE + rainStrength * 0.35 + wetness * 0.1; }

vec2 cloudWind(float time) {
    float t = time * CLOUD_SPEED;
    return vec2(t * 4.0, t * 1.3);
}

float remap(float v, float lo, float hi, float nlo, float nhi) {
    return nlo + (v - lo) * (nhi - nlo) / (hi - lo);
}

// densité dans la couche de cumulus ; "detail" ajoute l'érosion fine des bords
float cloudDensityAt(vec3 wp, bool detail, float time) {
    float h = (wp.y - CLOUD_HEIGHT) / CLOUD_THICKNESS;
    if (h <= 0.0 || h >= 1.0) return 0.0;
    vec2 wind = cloudWind(time);
    vec2 xz = wrapWorld(wp.xz) + wind;

    // carte météo : grandes zones nuageuses et éclaircies
    vec4 wm = texture(cloudWeatherTex, xz * (1.0 / 9000.0));
    float cov = saturate(cloudCoverage() + (wm.r - 0.5) * 1.1);
    float type = saturate(wm.g * 1.2 + 0.08); // 0 = étalé (stratocumulus), 1 = bourgeonnant (cumulus)

    // profil vertical : base nette et plate, sommet arrondi qui monte avec le type
    float topH = mix(0.45, 1.0, type) * mix(0.75, 1.0, cov);
    float prof = saturate(remap(h, 0.0, 0.07, 0.0, 1.0)) * saturate(remap(h, topH * 0.55, topH, 1.0, 0.0));
    if (prof <= 0.0) return 0.0;

    vec3 p = vec3(xz.x, wp.y - h * wind.x * 0.15, xz.y);
    vec4 s = texture(cloudShapeTex, p * (1.0 / 950.0));
    float lowFbm = s.g * 0.625 + s.b * 0.25 + s.a * 0.125;
    float base = remap(s.r, lowFbm - 1.0, 1.0, 0.0, 1.0);
    base *= prof;
    float d = saturate(remap(base, 1.0 - cov * 0.62, 1.0, 0.0, 1.0)) * cov;
    if (d <= 0.0) return 0.0;

    if (detail) {
        // tourbillons : la texture de détail est légèrement décalée avec la hauteur
        vec3 q = p * (1.0 / 85.0) + vec3(h * 0.6, -time * CLOUD_SPEED * 0.004, h * 0.4);
        vec3 dn = texture(cloudDetailTex, q).rgb;
        float dfbm = dn.r * 0.625 + dn.g * 0.25 + dn.b * 0.125;
        // bords vaporeux en bas, bourgeonnants en haut
        float er = mix(dfbm, 1.0 - dfbm, saturate(h * 5.0));
        d = saturate(remap(d, er * 0.65, 1.0, 0.0, 1.0));
    }
    // plus dense vers le haut (bases plus claires, coeur plus épais)
    return d * mix(0.7, 1.4, saturate(h * 1.6));
}

float cloudDensity(vec3 wp, bool detail) {
    float d = cloudDensityAt(wp, detail, frameTimeCounter);
    float b = timeWrapBlend();
    if (b > 0.0) d = mix(d, cloudDensityAt(wp, detail, frameTimeCounter - TIME_WRAP), b);
    return d;
}

// couche haute (altocumulus / cirrus), plane
float highCloudDensityAt(vec2 xzRaw, float time) {
    vec2 xz = wrapWorld(xzRaw) + cloudWind(time) * 1.6;
    vec4 wm = texture(cloudWeatherTex, xz * (1.0 / 14000.0) + 0.37);
    float s = texture(cloudShapeTex, vec3(xz * (1.0 / 2400.0), 0.31)).r;
    float s2 = texture(cloudShapeTex, vec3(xz * (1.0 / 600.0), 0.73)).g;
    float n = s * 0.7 + s2 * 0.3;
    float cov = saturate(wm.b * 1.2 - 0.25 + rainStrength * 0.3) * CLOUD_HIGH_AMOUNT;
    return saturate(remap(n, 1.0 - cov, 1.0, 0.0, 1.0));
}
float highCloudDensity(vec2 xz) {
    float d = highCloudDensityAt(xz, frameTimeCounter);
    float b = timeWrapBlend();
    if (b > 0.0) d = mix(d, highCloudDensityAt(xz, frameTimeCounter - TIME_WRAP), b);
    return d;
}

// Densité optique vers la lumière (6 pas de longueur croissante)
float cloudLightOD(vec3 p, vec3 Lw, float dither, bool far) {
    // nuages lointains : 4 pas plus longs (même trajet couvert), différence invisible à cette distance
    int n = far ? 4 : 6;
    float grow = far ? 2.6 : 1.75;
    float od = 0.0;
    float stepL = CLOUD_THICKNESS * 0.045;
    float t = stepL * (0.5 + dither * 0.5);
    // cône d'échantillonnage autour de la lumière : évite les stries alignées
    // sur la lune/le soleil (surtout au zénith, où tous les pas restaient dans
    // la même colonne verticale que le rayon de vue)
    vec3 hlp = abs(Lw.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 e1 = normalize(cross(Lw, hlp));
    vec3 e2 = cross(Lw, e1);
    const float rnd = 0.0; // cône fixe : aucun bruit, donc aucun scintillement
    for (int i = 0; i < n; i++) {
        float ang = (float(i) * 2.39996 + rnd * 6.2832);
        float rad = 0.05 * (float(i) + 0.5) / float(n);
        vec3 dir = normalize(Lw + (e1 * cos(ang) + e2 * sin(ang)) * rad);
        vec3 q = p + dir * t;
        od += cloudDensity(q, i < 2 && !far) * stepL;
        stepL *= grow;
        t += stepL;
    }
    return od * CLOUD_SIGMA;
}

// Diffusion multiple (approximation par octaves) : chaque octave est moins
// atténuée, contribue moins et est moins orientée vers l'avant
// phases des 4 octaves : ne dépendent que de l'angle, calculées une fois par rayon
vec4 cloudPhases(float mu) {
    vec4 ph;
    float c = 1.0;
    for (int i = 0; i < 4; i++) {
        ph[i] = mix(phaseHG(mu, 0.82 * c), phaseHG(mu, -0.25 * c), 0.28);
        c *= 0.5;
    }
    return ph;
}
vec3 cloudScatter(float od, vec4 ph, float powder, vec3 lightCol) {
    // octaves : atténuation a = 0.45^i, poids b = 0.5^i
    float s = exp(-od) * ph.x + 0.5 * exp(-od * 0.45) * ph.y
            + 0.25 * exp(-od * 0.2025) * ph.z + 0.125 * exp(-od * 0.091125) * ph.w;
    return lightCol * s * powder;
}

// vec4(lumière diffusée, transmittance)
vec4 renderClouds(vec3 dirW, vec3 Lw, vec3 lightCol, vec3 skyAmb, float dither, const int steps, float maxDist) {
    vec3 ro = cameraPosition;
    vec3 S = vec3(0.0);
    float T = 1.0;
    float mu = dot(dirW, Lw);
    // dos au soleil : effet poudre (bords sombres, coeur clair) ; face au soleil : bords argentés
    float powderMix = saturate(0.5 - mu * 0.5);
    vec4 phs = cloudPhases(mu);
    // nuit : nuages discrets ; soleil bas : les nuages (en altitude) captent
    // encore la lumière et s'embrasent
    float sunH = normalize(mat3(gbufferModelViewInverse) * sunPosition).y;
    float nightF = mix(0.15, 1.0, smoothstep(-0.05, 0.08, sunH));
    // soleil haut : lumière plus blanche dans les nuages (cumulus blancs, pas beiges)
    lightCol = mix(lightCol, vec3(luma(lightCol)), 0.4 * smoothstep(0.15, 0.6, sunH));
    // jour : nuages nettement moins lumineux ; nuit inchangée
    float dayC = smoothstep(-0.05, 0.08, sunH);
    float sunBoost = mix(6.5, 3.8, dayC) * nightF
                   * (1.0 + 1.5 * (1.0 - smoothstep(0.0, 0.3, sunH)) * step(0.0, sunH))
                   * mix(1.0, 0.78, smoothstep(0.3, 0.7, sunH)); // midi : sommets moins cramés, volume lisible

    if (abs(dirW.y) > 1e-4) {
        float tA = (CLOUD_HEIGHT - ro.y) / dirW.y;
        float tB = (CLOUD_TOP - ro.y) / dirW.y;
        float tmin = max(min(tA, tB), 0.0);
        float tmax = max(tA, tB);
        // caméra dans la couche : on démarre à la caméra
        if (ro.y > CLOUD_HEIGHT && ro.y < CLOUD_TOP) {
            tmin = 0.0;
            tmax = dirW.y > 0.0 ? tB : tA;
        }
        // trajet dans la couche limité : au ras de l'horizon des pas trop longs scintillent
        tmax = min(min(tmax, tmin + 2600.0), maxDist);
        if (tmax > tmin && tmin < 16000.0) {
            // grands pas dans le vide, puis pas 3x plus courts dès qu'on touche un nuage
            // (on recule d'un grand pas) : bords lisses, pas de tranches, coût presque inchangé
            float coarse = (tmax - tmin) / float(steps);
            float stepLen = coarse;
            float t = tmin + coarse * dither;
            float firstHit = -1.0;
            float od = 0.0;
            int lit = 0;
            for (int i = 0; i < steps * 2; i++) {
                if (t > tmax) break;
                vec3 p = ro + dirW * t;
                float d = cloudDensity(p, t < 2500.0);
                if (d > 0.0 && firstHit < 0.0) {
                    firstHit = t;
                    stepLen = coarse / 3.0;
                    t = max(t - coarse + stepLen * dither, tmin);
                    continue;
                }
                if (d > 0.003) {
                    float h = saturate((p.y - CLOUD_HEIGHT) / CLOUD_THICKNESS);
                    float sigma = d * CLOUD_SIGMA;
                    // densité vers la lumière : varie lentement le long du rayon, recalculée un pas sur deux
                    if ((lit & 1) == 0) od = cloudLightOD(p, Lw, dither, t > 1800.0);
                    lit++;
                    float powder = mix(1.0, 1.0 - exp(-sigma * 28.0), powderMix * 0.9);
                    vec3 sun = cloudScatter(od, phs, powder, lightCol) * sunBoost;
                    // ciel : plus clair en haut, sombre à la base ; un peu de rebond du sol
                    vec3 amb = skyAmb * mix(0.06 + 0.94 * h * h, 0.1 + 0.9 * h * h, dayC) * mix(0.9, 0.55, dayC) * mix(0.4, 1.0, nightF) + lightCol * 0.03 * (1.0 - h) * saturate(Lw.y * 3.0);
                    float a = exp(-sigma * stepLen);
                    // intégration à énergie conservée
                    S += T * (sun + amb) * (1.0 - a);
                    T *= a;
                    if (T < 0.01) break;
                }
                t += stepLen;
            }
            if (firstHit > 0.0) {
                // perspective aérienne : les nuages lointains se fondent dans le ciel
                float fade = exp(-firstHit * 0.000095) * smoothstep(0.0, 0.04, abs(dirW.y) + max(ro.y - CLOUD_TOP, 0.0) * 0.001);
                S *= fade;
                T = mix(1.0, T, fade);
            }
        }
    }

#ifdef HIGH_CLOUDS
    // couche haute, vue à travers les cumulus
    if (dirW.y > 0.01 && ro.y < CLOUD_HIGH && maxDist > 1e8) {
        float th = (CLOUD_HIGH - ro.y) / dirW.y;
        vec3 ph = ro + dirW * th;
        float dh = highCloudDensity(ph.xz);
        if (dh > 0.001) {
            float ah = 1.0 - exp(-dh * 0.8);
            float odh = highCloudDensity(ph.xz + Lw.xz * 60.0) * 1.2;
            vec3 colH = cloudScatter(odh, phs, 1.0, lightCol) * 1.6 + skyAmb * 0.55;
            float fh = exp(-th * 0.00005) * smoothstep(0.0, 0.08, dirW.y);
            S += T * colH * ah * fh;
            T *= 1.0 - ah * fh;
        }
    }
#endif
    return vec4(S, T);
}

// Nuages bon marché (reflets de l'eau) : un échantillon au milieu de la couche
vec4 renderCloudsCheap(vec3 dirW, vec3 lightCol, vec3 skyAmb) {
    if (dirW.y < 0.01) return vec4(0.0, 0.0, 0.0, 1.0);
    float t = (CLOUD_HEIGHT + CLOUD_THICKNESS * 0.3 - cameraPosition.y) / dirW.y;
    if (t <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
    vec3 p = cameraPosition + dirW * t;
    float d = cloudDensity(p, false);
    float a = 1.0 - exp(-d * CLOUD_SIGMA * CLOUD_THICKNESS * 0.5);
    float fade = exp(-t * 0.000095);
    vec3 col = lightCol * 0.45 + skyAmb * 0.5;
    return vec4(col * a * fade, 1.0 - a * fade);
}

// Ombre des nuages au sol, à partir du point du plan des nuages touché le long de la lumière
const float CLOUD_SHADOW_PLANE = CLOUD_HEIGHT + CLOUD_THICKNESS * 0.25;
const int CLOUD_SHADOW_MAP_RES = 256;
const float CLOUD_SHADOW_MAP_RANGE = 1024.0; // demi-largeur couverte (blocs) : 8 blocs par texel (ombres de nuages très floues de toute façon)
float cloudShadowAtPlane(vec3 p, vec3 Lw) {
    float d = cloudDensity(p, false) + cloudDensity(p + Lw * (CLOUD_THICKNESS * 0.35 / Lw.y), false);
    return mix(1.0, exp(-d * CLOUD_THICKNESS * CLOUD_SIGMA * 0.6), 0.85);
}
#ifndef NO_CLOUD_SHADOW_MAP
uniform sampler2D colortex11; // carte précalculée (prepare1)
#endif
float cloudShadow(vec3 wp, vec3 Lw) {
    if (Lw.y < 0.03) return 1.0;
    float t = (CLOUD_SHADOW_PLANE - wp.y) / Lw.y;
    if (t <= 0.0) return 1.0;
#ifndef NO_CLOUD_SHADOW_MAP
    // position relative à la projection de la caméra (précision indépendante des coordonnées monde)
    vec2 rel = (wp.xz - cameraPosition.xz) + Lw.xz * ((cameraPosition.y - wp.y) / Lw.y);
    vec2 uv = rel / (2.0 * CLOUD_SHADOW_MAP_RANGE) + 0.5;
    if (all(greaterThan(uv, vec2(0.002))) && all(lessThan(uv, vec2(0.998)))) return texture(colortex11, uv).r;
#endif
    return cloudShadowAtPlane(wp + Lw * t, Lw);
}
#endif
