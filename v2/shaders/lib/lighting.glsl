// Papillon Shaders - éclairage direct calculé à l'écriture (pas de passe différée : très rapide)
#ifndef LIGHTING_GLSL
#define LIGHTING_GLSL
#include "/lib/common.glsl"
#include "/lib/vclouds.glsl"

// #ifdef simple : Iris ne reconnaît l'option du menu que sous cette forme
#ifdef SHADOWS
#if !defined NETHER && !defined END
#define USE_SHADOWS
#endif
#endif
#ifdef USE_SHADOWS
uniform sampler2DShadow shadowtex0; // avec translucides
uniform sampler2DShadow shadowtex1; // opaque seul
uniform sampler2D shadowcolor0;     // couleur des verres, alpha 0 = eau
// motif de caustiques (projeté le long de la lumière), animé
float caustics(vec3 worldPos, vec3 Lw) {
    vec2 q = worldPos.xz - Lw.xz / max(Lw.y, 0.2) * worldPos.y;
    float t = frameTimeCounter * 0.6;
    float a = vnoise(q * 0.9 + vec2(t, t * 0.7));
    float b = vnoise(q * 1.3 - vec2(t * 0.8, -t));
    return 0.45 + 1.7 * pow(1.0 - abs(a - b), 7.0);
}
// ombre nette au contact, plus douce quand l'objet est loin (lectures à comparaison matérielle, filtrées 2x2)
// renvoie une visibilité colorée : verre teinté = ombre colorée, eau = caustiques
vec3 shadowAt(vec3 playerPos, vec3 worldN, float NdotL) {
    float dist = length(playerPos);
    if (dist > shadowDistance * 0.97) return vec3(1.0);
    float texel = 2.0 / float(shadowMapResolution);
    vec3 bias = worldN * (0.07 + 0.16 * dist / shadowDistance) * (2048.0 / float(shadowMapResolution)) * (1.3 - NdotL * 0.6);
    vec4 sc = shadowProjection * (shadowModelView * vec4(playerPos + bias, 1.0));
    vec3 p = distortShadow(sc.xyz) * 0.5 + 0.5;
    p.z -= 0.00025;
    float r = (2.0 / 2048.0) * SHADOW_SOFTNESS * 1.2; // même pénombre quelle que soit la résolution
    // disque de Vogel tourné par pixel : pénombre lisse, sans motif
    #ifdef FSH
    float rot = temporal(hash12(gl_FragCoord.xy)) * 6.2832;
#else
    float rot = 0.0;
#endif
    // distance de l'objet qui fait l'ombre : on compte ce qui cache encore 1, 3 puis 8 blocs plus haut
    float zb = abs(shadowProjection[2][2]) * 0.125; // un bloc, en profondeur de carte
    vec3 far3 = vec3(0.0);
    float c6[6], occ = 0.0, occH = 0.0, s = 1.0;
    for (int i = 0; i < 6; i++) {
        float a = (float(i) + 0.5) * 2.39996 + rot;
        vec2 o = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 6.0) * r * 2.0;
        c6[i] = 1.0 - texture(shadowtex1, p + vec3(o, 0.0));
        occ += c6[i];
    }
    if (occ > 5.99) return vec3(smoothstep(shadowDistance * 0.8, shadowDistance * 0.97, dist)); // tout le voisinage est à l'ombre : rien à adoucir
    if (occ > 0.0) for (int i = 0; i < 6; i += 2) { // une lecture sur deux suffit pour la hauteur : le TAA en fait la moyenne
        float c = c6[i];
        if (c > 0.0) {
            float a = (float(i) + 0.5) * 2.39996 + rot;
            vec2 o = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 6.0) * r * 2.0;
            occH += c;
            far3 += 1.0 - vec3(texture(shadowtex1, p + vec3(o, -zb)), texture(shadowtex1, p + vec3(o, -zb * 3.0)), texture(shadowtex1, p + vec3(o, -zb * 8.0)));
        }
    }
    if (occ > 0.0) { // plein soleil : rien à filtrer
        far3 = min(far3 / max(occH, 1e-3), vec3(1.0));
        // jamais plus fin que la carte d'ombre, sinon ses pixels se voient
        r = max(r * (0.45 + far3.x * 0.3 + far3.y * 0.5 + far3.z * 0.9), 1.8 / float(shadowMapResolution));
        s = 0.0;
        for (int i = 0; i < SHADOW_SAMPLES; i++) {
            float fi = float(i) + 0.5;
            float a = fi * 2.39996 + rot;
            vec2 o = vec2(cos(a), sin(a)) * sqrt(fi / float(SHADOW_SAMPLES)) * r;
            s += texture(shadowtex1, p + vec3(o, 0.0));
        }
        s /= float(SHADOW_SAMPLES);
    }
    vec3 vis = vec3(s);
    if (s > 0.0) {
        // derrière un translucide (vu du soleil) ?
        // éclairé par l'opaque mais caché par la carte avec translucides = derrière du verre ou de l'eau
        float tr = max(texture(shadowtex1, p) - texture(shadowtex0, p), 0.0);
        if (tr > 0.0) {
            vec4 sc0 = texture(shadowcolor0, p.xy);
            vec3 Lw = lightDirW();
            vec3 tintC = sc0.a < 0.5 ? vec3(0.55, 0.92, 1.0) * caustics(playerPos + cameraPosition, Lw)
                                     : toLinear(sc0.rgb) * 1.2;
            vis *= mix(vec3(1.0), tintC, tr);
        }
    }
    // fondu au bord de la distance des ombres
    return mix(vis, vec3(1.0), smoothstep(shadowDistance * 0.8, shadowDistance * 0.97, dist));
}
#else
vec3 shadowAt(vec3 playerPos, vec3 worldN, float NdotL) { return vec3(1.0); }
#endif

uniform int heldBlockLightValue;  // lumière de l'objet tenu, main droite puis main gauche
uniform int heldBlockLightValue2;
uniform vec3 relativeEyePosition; // caméra - yeux du joueur : nul en vue normale, pas en F5
// force de la lumière des blocs selon leur niveau (0..1) : montée douce, s'éteint loin des sources
float blockGlow(float l) { return (pow(l, 4.0) * 5.0 + pow(l, 10.0) * 4.0) * smoothstep(0.45, 0.8, l); }

// albedo linéaire, normale monde, lumières (bloc, ciel), sss = feuillage (0..1)
vec3 shade(vec3 albedo, vec3 playerPos, vec3 worldN, vec2 lm, float sss, float emissive) {
    float sunH = sunDirW().y;
    vec3 Lw = lightDirW();
    float NdotL = dot(worldN, Lw);
    // lumière des blocs : torche chaude, montée douce
    // flamme : léger vacillement commun (lent, jamais de clignotement)
    float flick = 0.94 + 0.06 * vnoise(vec2(frameTimeCounter * 3.1, 0.5));
    // même intensité à l'écran de jour comme de nuit (l'exposition nocturne ne la gonfle pas)
    #if defined NETHER || defined END
    float ec = 0.5;
#else
    float ec = 0.22 / timeExposure(sunDirW().y);
#endif
    // torches : la nuit elles gardent une vraie flaque de lumière (pas de compensation complète)
#if defined NETHER || defined END
    float ecB = ec;
#else
    float ecB = mix(0.6, ec, dayF(sunDirW().y));
#endif
    float glow = blockGlow(lm.x);
    int held = max(heldBlockLightValue, heldBlockLightValue2);
    if (held > 0) { // torche en main : éclaire comme une torche posée ; les faces tournées vers elle un peu plus (relief)
        vec3 d = playerPos + relativeEyePosition;
        float dl = sqrt(dot(d, d) + 2.0); // + 2 : la main elle-même n'est pas brûlée
        float h = blockGlow(saturate((float(held) - dl) / 15.0)) * (0.5 + 0.3 * max(-dot(worldN, d) / dl, 0.0));
        glow = sqrt(glow * glow + h * h); // s'ajoute aux torches posées sans double éclat
    }
    vec3 block = vec3(1.0, 0.42, 0.13) * glow * flick * ecB;
#if !defined NETHER && !defined END
    float skyLit = lm.y * lm.y * smoothstep(-0.1, 0.1, sunDirW().y);
    // sous un ciel clair : lueur discrète à midi, halo doré (pas orange) au couchant
    block *= mix(1.0, mix(0.9, 0.25, dayF(sunDirW().y)), skyLit);
    block = mix(block, luma(block) * vec3(1.0, 0.65, 0.3) * 1.6, skyLit); // en plein jour le soleil domine
#endif
    emissive *= 2.2 * ec;
#if defined NETHER
    vec3 amb = toLinear(fogColor) * 0.65 + vec3(0.112, 0.062, 0.050);
    return albedo * (amb + block + emissive);
#elif defined END
    vec3 amb = mix(vec3(0.105, 0.052, 0.165), vec3(0.082, 0.078, 0.150), worldN.y * 0.5 + 0.5); // lueur des aurores par le haut, violet du vide par le bas
#ifdef AURORA
    // la lueur des aurores glisse lentement sur les faces tournées vers le ciel
    float glint = smoothstep(0.45, 0.72, endNoise((playerPos.xz + cameraPosition.xz) * 0.03 + vec2(frameTimeCounter * 0.02, 0.0)));
    // plus bleue que l'aurore : sur la pierre jaune de l'End, le vert virait au kaki
    amb += vec3(0.030, 0.046, 0.085) * glint * max(worldN.y, 0.0) * AURORA_STRENGTH;
#endif
    return albedo * (amb + block + vec3(0.16, 0.125, 0.255) * max(NdotL, 0.0) + emissive);
#else
    float sky = lm.y * lm.y;
    // ciel : un peu plus fort sur les faces tournées vers le haut
    // feuillage : de jour la lumière rebondit entre les feuilles, le dessous n'est pas noir
    vec3 amb = skyAmbient(sunH) * sky * mix(0.7 + 0.3 * worldN.y, 1.9, sss * dayF(sunH));
    // plein jour : soleil renvoyé par le sol, l'ombre reste lisible (surtout les côtés et les dessous)
    amb += directLight(sunH) * vec3(1.0, 0.95, 0.8) * (0.075 - 0.052 * worldN.y) * sky * (1.0 - sss) * dayF(sunH) * (1.0 - rainStrength);
    float diff = sss > 0.0 ? mix(max(NdotL, 0.0), 0.6 + 0.4 * abs(NdotL), sss) : max(NdotL, 0.0);
    vec3 direct = vec3(0.0);
    if (diff > 0.0 && lm.y > 0.02) {
        vec3 sh = shadowAt(playerPos, worldN, max(NdotL, 0.0));
        // grottes : pas de fuite de lumière
        sh *= smoothstep(0.02, 0.25, lm.y);
        float filtered = 1.0 - luma(sh);
#ifdef CLOUD_SHADOWS
#ifdef VOLUMETRIC_CLOUDS
        float cs = cloudShadow(playerPos + cameraPosition, Lw);
        sh *= cs;
        filtered *= cs;
        // sous un nuage : la lumière du soleil diffusée par le nuage reste (gris doux, pas bleuté)
        amb = amb * mix(vec3(1.0), vec3(1.0, 1.0, 0.8), 1.0 - cs) + directLight(sunH) * (1.0 - cs) * 0.12 * smoothstep(0.25, 0.8, lm.y);
#endif
#endif
        direct = directLight(sunH) * diff * sh * mix(1.0, 0.95, smoothstep(0.2, 0.6, sunH)); // midi : herbe pas brûlée, couchant intact
        // feuillage en contre-jour : la lumière traverse et prend la couleur de la feuille
        if (sss > 0.0) {
            float back = pow(max(dot(normalize(playerPos), Lw), 0.0), 4.0);
            direct += directLight(sunH) * back * sh * sss * 0.55 * (albedo + 0.05);
            // arbres à l'ombre d'eux-mêmes : un peu de soleil vert-doré filtre entre les feuilles
            direct += directLight(sunH) * vec3(0.85, 1.0, 0.45) * filtered * (0.13 + 0.15 * back) * smoothstep(0.3, 0.8, lm.y);
        }
    }
    vec3 minLight = vec3(0.012, 0.014, 0.02) * (1.0 + nightVision * 20.0);
    return albedo * (amb + direct + block + minLight + emissive);
#endif
}

// houle de la lave, de -1 à 1 : longues vagues lentes qui se croisent, comme un liquide épais
float lavaSwell(vec2 p) {
    float t = frameTimeCounter;
    return 0.45 * sin(dot(p, vec2(0.55, 0.30)) + t * 0.60) + 0.33 * sin(dot(p, vec2(-0.38, 0.72)) + t * 0.47) + 0.22 * sin(dot(p, vec2(1.15, -0.80)) - t * 0.85);
}

// ondulation des plantes et de la lave (identique dans la passe d'ombre)
vec3 wave(vec3 worldPos, float id, bool top) {
    if (id == 10007.0) {
        // seule la surface libre bouge : le bas des blocs et les chutes pleines (hauteur entière) restent en place
        float f = fract(worldPos.y);
        return vec3(0.0, f > 0.03 && f < 0.97 ? min(0.10, f * 0.5) * lavaSwell(worldPos.xz) : 0.0, 0.0);
    }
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
