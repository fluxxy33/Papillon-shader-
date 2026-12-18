// Papillon Aurore - éclairage direct calculé à l'écriture (pas de passe différée : très rapide)
#ifndef LIGHTING_GLSL
#define LIGHTING_GLSL
#include "/lib/common.glsl"

#if defined SHADOWS && !defined NETHER && !defined END
uniform sampler2DShadow shadowtex1;
// 4 lectures avec comparaison matérielle (chacune filtrée 2x2) : pénombre douce pour un coût minime
float shadowAt(vec3 playerPos, vec3 worldN, float NdotL) {
    float dist = length(playerPos);
    if (dist > shadowDistance * 0.97) return 1.0;
    float texel = 2.0 / float(shadowMapResolution);
    vec3 bias = worldN * (0.07 + 0.16 * dist / shadowDistance) * (2048.0 / float(shadowMapResolution)) * (1.3 - NdotL * 0.6);
    vec4 sc = shadowProjection * (shadowModelView * vec4(playerPos + bias, 1.0));
    vec3 p = distortShadow(sc.xyz) * 0.5 + 0.5;
    p.z -= 0.00025;
    float r = texel * SHADOW_SOFTNESS * 0.9;
    float s = texture(shadowtex1, p + vec3(-r, -r * 0.4, 0.0))
            + texture(shadowtex1, p + vec3( r * 0.4, -r, 0.0))
            + texture(shadowtex1, p + vec3( r,  r * 0.4, 0.0))
            + texture(shadowtex1, p + vec3(-r * 0.4,  r, 0.0));
    // fondu au bord de la distance des ombres
    return mix(s * 0.25, 1.0, smoothstep(shadowDistance * 0.8, shadowDistance * 0.97, dist));
}
#else
float shadowAt(vec3 playerPos, vec3 worldN, float NdotL) { return 1.0; }
#endif

// albedo linéaire, normale monde, lumières (bloc, ciel), sss = feuillage (0..1)
vec3 shade(vec3 albedo, vec3 playerPos, vec3 worldN, vec2 lm, float sss, float emissive) {
    float sunH = sunDirW().y;
    vec3 Lw = lightDirW();
    float NdotL = dot(worldN, Lw);
    // lumière des blocs : torche chaude, montée douce
    // flamme : léger vacillement commun (lent, jamais de clignotement)
    float flick = 0.94 + 0.06 * vnoise(vec2(frameTimeCounter * 3.1, 0.5));
    vec3 block = vec3(1.0, 0.58, 0.28) * (pow(lm.x, 3.2) * 2.2 + pow(lm.x, 9.0) * 3.0) * flick;
#if defined NETHER
    vec3 amb = toLinear(fogColor) * 0.55 + vec3(0.08, 0.04, 0.03);
    return albedo * (amb + block + emissive * 4.0);
#elif defined END
    vec3 amb = vec3(0.10, 0.07, 0.16);
    return albedo * (amb + block + vec3(0.25, 0.2, 0.35) * max(NdotL, 0.0) + emissive * 4.0);
#else
    float sky = lm.y * lm.y;
    // ciel : un peu plus fort sur les faces tournées vers le haut
    vec3 amb = skyAmbient(sunH) * sky * (0.7 + 0.3 * worldN.y);
    float diff = sss > 0.0 ? mix(max(NdotL, 0.0), 0.6 + 0.4 * abs(NdotL), sss) : max(NdotL, 0.0);
    vec3 direct = vec3(0.0);
    if (diff > 0.0 && lm.y > 0.02) {
        float sh = shadowAt(playerPos, worldN, max(NdotL, 0.0));
        // grottes : pas de fuite de lumière
        sh *= smoothstep(0.02, 0.25, lm.y);
        direct = directLight(sunH) * diff * sh;
        // feuillage en contre-jour : la lumière traverse et prend la couleur de la feuille
        if (sss > 0.0) {
            float back = pow(max(dot(normalize(playerPos), Lw), 0.0), 4.0);
            direct += directLight(sunH) * back * sh * sss * 0.55 * (albedo + 0.05);
        }
    }
    vec3 minLight = vec3(0.012, 0.014, 0.02) * (1.0 + nightVision * 20.0);
    return albedo * (amb + direct + block + minLight + emissive * 4.0);
#endif
}

// ondulation des plantes (identique dans la passe d'ombre)
vec3 wave(vec3 worldPos, float id, bool top) {
#ifdef WAVING_PLANTS
    float t = frameTimeCounter;
    float amp = 0.0;
    if (id == 10004.0) amp = 0.045;                                   // feuilles
    else if ((id == 10001.0 || id == 10002.0) && top) amp = 0.11;     // herbes, fleurs (haut)
    else if (id == 10003.0) amp = 0.0;
    if (amp == 0.0) return vec3(0.0);
    vec2 w = worldPos.xz * 0.35;
    float gust = 0.6 + 0.4 * sin(t * 0.7 + worldPos.x * 0.05);
    vec3 o = vec3(sin(t * 1.9 + w.x + w.y), sin(t * 2.6 + w.y * 1.3) * 0.3, cos(t * 1.6 + w.x * 1.2));
    return o * amp * gust * (1.0 + rainStrength);
#else
    return vec3(0.0);
#endif
}
#endif
