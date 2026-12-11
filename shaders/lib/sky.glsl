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

uniform int moonPhase;

// Lune procédurale : sphère vue de face, éclairée selon la phase (0 = pleine),
// réflectance de Lommel-Seeliger (pleine lune plate, sans assombrissement du bord),
// mers sombres, cratères, lumière cendrée et auréole
vec3 renderMoon(vec3 dirW, vec3 moonDir, float ang, float aa, out float cover) {
    const float r = 0.034;
    cover = 0.0;
    // auréole bleutée large et douce (lune « lumineuse » comme dans les références)
    vec3 col = vec3(0.6, 0.72, 1.0) * (exp(-ang * 40.0) * 0.03 + exp(-ang * 9.0) * 0.006);
    if (ang > r + max(aa, r * 0.09)) return col;
    vec3 up = abs(moonDir.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 e1 = normalize(cross(up, moonDir));
    vec3 e2 = cross(moonDir, e1);
    vec2 q = vec2(dot(dirW, e1), dot(dirW, e2)) / r;
    float d2 = dot(q, q);
    vec3 n = vec3(q, sqrt(max(1.0 - d2, 0.0)));
    float ph = float(moonPhase) * (PI / 4.0);
    vec3 L = vec3(-sin(ph), 0.0, cos(ph)); // côté éclairé comme dans les références (quartier : à droite)
    float nl = dot(n, L);
    // Lommel-Seeliger adouci vers Lambert : terminateur progressif, bord éclairé lumineux
    float ls = saturate(nl) / max(saturate(nl) + n.z, 0.05) * 2.0;
    // quasi lambertien : bord éclairé le plus lumineux, long dégradé vers la face sombre
    // lumière concentrée vers le bord éclairé, long dégradé vers le terminateur (comme Bliss)
    // pleine lune : réflectance plate (léger assombrissement du bord) ;
    // vers le quartier : quasi lambertien enveloppant, long dégradé jusqu'au terminateur
    float lamb = pow(saturate((nl + 0.15) / 1.15), 1.7) * 1.7;
    float k = mix(0.2, 0.85, abs(sin(ph)));
    float lit = mix(ls * smoothstep(-0.05, 0.4, nl), lamb, k) * mix(0.8, 1.0, n.z);
    // albédo : mers (basse fréquence) + régolithe + cratères
    vec2 t = q * 1.6 + 7.3;
    float maria = smoothstep(0.42, 0.68, valueNoise(t) * 0.6 + valueNoise(t * 2.3 + 1.7) * 0.4);
    float alb = mix(0.82, 0.62, maria) * (0.96 + 0.08 * valueNoise(q * 11.0)); // mers douces, surface lisse
    vec2 cc = q * 5.0;
    vec2 cell = floor(cc);
    vec2 cp = vec2(hash12(cell), hash12(cell + 9.1)) * 0.6 + 0.2;
    float cd = length(fract(cc) - cp) / (0.12 + 0.2 * hash12(cell + 3.3));
    if (hash12(cell + 5.7) > 0.55) alb *= 1.0 - 0.07 * smoothstep(1.0, 0.6, cd) + 0.05 * smoothstep(0.6, 1.0, cd) * smoothstep(1.3, 1.0, cd);
    // bord légèrement flou (diffusion atmosphérique), la lune masque l'auréole derrière elle
    float disk = 1.0 - smoothstep(r - max(aa, r * 0.09), r + max(aa, r * 0.09), ang);
    // masque progressif : pas d'anneau sombre dans la bande floue du bord
    col *= 1.0 - disk * disk * disk;
    cover = disk * disk;
    // assez sombre pour que le tonemap garde le dégradé (sinon tout le disque sature en blanc) ;
    // face sombre : disque gris terne (lumière cendrée), distinct du ciel
    col += vec3(0.86, 0.9, 1.0) * alb * (lit * 0.14 + 0.0045) * disk; // gris lavande lumineux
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
    const float r = 0.017;
    float ang = acos(clamp(cosA, -1.0, 1.0));
    float aa = 1.5 / (gbufferProjection[1][1] * viewHeight); // taille angulaire d'un pixel (pas de fwidth : aussi appelé en vertex)
    // le disque plonge derrière l'horizon de la mer
    float disk = (1.0 - smoothstep(r - aa, r + aa, ang)) * smoothstep(-0.003, 0.003, dirW.y);
    // halo brumeux autour du soleil bas (diffusion de Mie dans l'air chargé)
    float lowSun = (1.0 - smoothstep(0.0, 0.35, sunDir.y)) * smoothstep(-0.06, 0.02, sunDir.y);
    col += sunDiskColor() * phaseHG(cosA, 0.88) * 0.05 * lowSun * (1.0 - rainStrength);
    if (disk > 0.0) {
        // assombrissement centre-bord de la photosphère (plus rouge sur le bord)
        float mu = sqrt(saturate(1.0 - sqr(ang / r)));
        vec3 limb = 1.0 - vec3(0.45, 0.6, 0.75) * (1.0 - mu);
        // soleil bas : disque moins éblouissant, il garde sa teinte orangée dans le tonemap
        col += sunDiskColor() * disk * limb * 90.0 * mix(0.12, 1.0, smoothstep(0.0, 0.3, sunDir.y)) * (1.0 - rainStrength);
    }
    // couronne / auréole autour du disque (toujours, plus large par temps chargé)
    col += sunDiskColor() * (exp(-ang * 70.0) * 1.6 + exp(-ang * 12.0) * 0.04) * (1.0 - rainStrength) * smoothstep(-0.05, 0.02, dirW.y);
    // lune
    vec3 moonDir = normalize(mat3(gbufferModelViewInverse) * moonPosition);
    float angM = acos(clamp(dot(dirW, moonDir), -1.0, 1.0));
    float moonCover;
    vec3 moonCol = renderMoon(dirW, moonDir, angM, aa, moonCover);
    float moonVis = (1.0 - rainStrength * 0.9) * smoothstep(-0.02, 0.01, dirW.y);
    // le disque lunaire cache le ciel (et les étoiles) situés derrière lui
    col = col * (1.0 - 0.8 * moonCover * moonVis) + moonCol * moonVis;
#ifdef STARS
    float night = smoothstep(0.05, -0.2, sunDir.y) * (1.0 - rainStrength);
    if (night > 0.0 && dirW.y > -0.05) {
        vec3 c = celestialCoord(dirW);
        col += starField(c) * starColor(c) * night * 0.03 * smoothstep(-0.05, 0.15, dirW.y) * (1.0 - moonCover);
    }
#endif
    return col;
#endif
}
#endif
