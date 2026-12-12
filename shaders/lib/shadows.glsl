// Distorsion et échantillonnage des ombres (PCSS + ombres colorées)
#ifndef SHADOWS_GLSL
#define SHADOWS_GLSL
#include "/lib/common.glsl"

vec3 distortShadow(vec3 p) {
    float f = (1.0 - SHADOW_DISTORT) + length(p.xy) * SHADOW_DISTORT;
    p.xy /= f;
    p.z *= 0.25;
    return p;
}
float shadowDistortFactor(vec2 p) {
    return (1.0 - SHADOW_DISTORT) + length(p) * SHADOW_DISTORT;
}

#ifdef SHADOW_SAMPLERS
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

vec3 playerToShadowClip(vec3 playerPos) {
    return (shadowProjection * (shadowModelView * vec4(playerPos, 1.0))).xyz;
}

// Un échantillon, avec ombres colorées pour les blocs translucides
vec3 shadowTap(vec2 uv, float z) {
    float s0 = step(z, texture(shadowtex0, uv).r);
#ifdef COLORED_SHADOWS
    if (s0 > 0.5) return vec3(1.0);
    float s1 = step(z, texture(shadowtex1, uv).r);
    if (s1 < 0.5) return vec3(0.0);
    vec4 c = texture(shadowcolor0, uv);
    return c.rgb;
#else
    return vec3(s0);
#endif
}

// Teinte des translucides au centre, sans flou : le PCSS ne filtre que l'opaque,
// sinon les caustiques (cellules de 2 blocs) sont effacées par la pénombre
vec3 translucentTint(vec2 uv, float z) {
    if (z <= texture(shadowtex0, uv).r) return vec3(1.0);
#ifdef COLORED_SHADOWS
    if (z > texture(shadowtex1, uv).r) return vec3(1.0); // opaque : géré par la visibilité
    return texture(shadowcolor0, uv).rgb;
#else
    return vec3(0.0); // sans ombres colorées, un translucide ombre totalement
#endif
}

// playerPos : position relative au joueur, worldN : normale monde
// renvoie la visibilité (colorée) de la source de lumière
vec3 getShadow(vec3 playerPos, vec3 worldN, float NdotL, bool foliage, float dither) {
    vec3 clip = playerToShadowClip(playerPos);
    float f = shadowDistortFactor(clip.xy);
    float res = float(shadowMapResolution);
    // décalage le long de la normale, proportionnel à la taille d'un texel
    float offset = (0.04 + 0.32 * f) * (2048.0 / res) * (shadowDistance / 160.0);
    vec3 bias = foliage ? normalize(mat3(gbufferModelViewInverse) * shadowLightPosition) * offset * 0.8
                        : worldN * offset * (1.2 - 0.6 * saturate(NdotL));
    playerPos += bias;
    // transformation affine : on décale le point déjà projeté au lieu de tout reprojeter
    clip += mat3(shadowProjection) * (mat3(shadowModelView) * bias);
    vec3 sc = distortShadow(clip) * 0.5 + 0.5;
    if (any(greaterThan(abs(sc.xy - 0.5), vec2(0.5)))) return vec3(1.0);
    float z = sc.z - 0.00004;

    float phi = dither * TAU;
    float texel = 1.0 / res;
    float baseRadius = texel * (0.6 + 0.6 * SHADOW_SOFTNESS);
    float worldToUV = 1.0 / (2.0 * shadowDistance); // 1 bloc en UV non distordu

    float radius = baseRadius;
#ifdef PCSS
    // recherche des bloqueurs
    float blocker = 0.0; float count = 0.0;
    float searchR = worldToUV * 1.2 * SHADOW_SOFTNESS / f + baseRadius;
    for (int i = 0; i < 6; i++) {
        vec2 o = vogelDisk(i, 6, phi) * searchR;
        float d = texture(shadowtex1, sc.xy + o).r;
        if (d < z) { blocker += d; count += 1.0; }
    }
    if (count < 0.5) {
        // aucun bloqueur opaque : seuls les translucides peuvent ombrer
        return shadowTap(sc.xy, z);
    }
    // tous les points de recherche sont bloqués : on est au coeur de l'ombre, inutile de filtrer
    if (count > 5.5) return vec3(0.0);
    blocker /= count;
    // contact plus dur : petits occulteurs proches (joueur, poteaux) nets
    float penumbra = (z - blocker) * 0.15 * SHADOW_SOFTNESS / f;
    radius = clamp(baseRadius + penumbra, baseRadius, searchR);
#endif
    // au loin un texel d'ombre couvre plusieurs pixels : moitié des échantillons (le TAA lisse)
    // la nuit (lune, lumière ~50× plus faible) aussi : la pénombre lunaire n'a pas besoin du filtrage plein
    bool halfN = dot(playerPos, playerPos) > 4096.0 || dot(sunPosition, shadowLightPosition) < 0.0;
    int n = halfN ? max(SHADOW_SAMPLES / 2, 4) : SHADOW_SAMPLES;
    float vis = 0.0;
    for (int i = 0; i < n; i++) {
        vec2 o = vogelDisk(i, n, phi) * radius;
        vis += step(z, texture(shadowtex1, sc.xy + o).r);
    }
    vis /= float(n);
    return vis > 0.0 ? vis * translucentTint(sc.xy, z) : vec3(0.0);
}

// Ombre opaque seule (surface de l'eau)
float getShadowOpaque(vec3 playerPos) {
    vec3 sc = distortShadow(playerToShadowClip(playerPos)) * 0.5 + 0.5;
    if (any(greaterThan(abs(sc.xy - 0.5), vec2(0.5)))) return 1.0;
    return step(sc.z - 0.0002, texture(shadowtex1, sc.xy).r);
}

// Version rapide (1 échantillon) pour le volumétrique
vec3 getShadowFast(vec3 playerPos) {
    vec3 sc = distortShadow(playerToShadowClip(playerPos)) * 0.5 + 0.5;
    if (any(greaterThan(abs(sc.xy - 0.5), vec2(0.5)))) return vec3(1.0);
    return shadowTap(sc.xy, sc.z - 0.0001);
}
#endif

#endif
