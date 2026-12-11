// Modèle d'éclairage partagé (différé et forward)
// Nécessite : SHADOW_SAMPLERS défini avant l'inclusion
#ifndef LIGHTING_GLSL
#define LIGHTING_GLSL
#include "/lib/shadows.glsl"
#include "/lib/clouds.glsl"
#include "/lib/skydata.glsl"
#include "/lib/voxel.glsl"

vec3 blockLightColor() {
#if BLOCKLIGHT_TEMP == 0
    return vec3(1.0, 0.56, 0.26);
#elif BLOCKLIGHT_TEMP == 1
    return vec3(1.0, 0.70, 0.45);
#else
    return vec3(1.0, 0.86, 0.72);
#endif
}

// Atténuation douce, proche d'une loi en carré inverse
float blockLightFalloff(float lx) {
    if (lx <= 0.0) return 0.0;
    float d = 15.0 * (1.0 - lx);
    // coupure progressive : la lumière retombe dans le noir à ~8 blocs (comme les références)
    return smoothstep(0.3, 0.8, lx) / sqr(1.0 + 0.65 * d);
}

uniform int heldItemId;
uniform int heldItemId2;

// couleur de la lumière tenue en main (même couleur que le bloc posé)
vec3 handLightColor() {
    int id = heldBlockLightValue >= heldBlockLightValue2 ? heldItemId : heldItemId2;
    if (id >= 10100 && id <= 10129) {
        vec3 c = voxelLightColor(uint(id - 10100 + 1));
        return c / max(max(c.r, max(c.g, c.b)), 1e-3);
    }
    if (id == 10123) return vec3(1.0, 0.45, 0.12);
    return blockLightColor();
}

float handLight(vec3 viewPos) {
#ifdef HAND_LIGHT
    float hl = float(max(heldBlockLightValue, heldBlockLightValue2)) / 15.0;
    return saturate(hl - length(viewPos) / 15.0);
#else
    return 0.0;
#endif
}

vec3 fresnelSchlick(float cosT, vec3 f0) {
    return f0 + (1.0 - f0) * pow(1.0 - saturate(cosT), 5.0);
}

float ggxSpecular(vec3 N, vec3 V, vec3 L, float rough) {
    vec3 H = normalize(L + V);
    float NdotH = saturate(dot(N, H));
    float LdotH = saturate(dot(L, H));
    float a = max(rough * rough, 0.0025);
    float a2 = a * a;
    float den = NdotH * NdotH * (a2 - 1.0) + 1.0;
    float D = a2 / (PI * den * den);
    float vis = 0.25 / max(LdotH * LdotH, 0.05);
    return D * vis;
}

vec3 lightDirWorld() { return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition); }

// Visibilité de la lumière directe (ombres + nuages + fuites en grotte)
vec3 shadowVisibility(vec3 playerPos, vec3 worldN, float NdotL, bool foliage, float skylight, float dither) {
    // grottes (aucune lumière du ciel) : résultat nul de toute façon, on saute la carte d'ombre
    if (skylight <= 0.0) return vec3(0.0);
    vec3 shadow = vec3(1.0);
    float skyFallback = smoothstep(0.82, 0.97, skylight);
#ifdef SHADOWS
    float dist = length(playerPos);
    float fade = smoothstep(shadowDistance * 0.8, shadowDistance * 0.95, dist);
    if (fade < 1.0) shadow = getShadow(playerPos, worldN, NdotL, foliage, dither);
    shadow = mix(shadow, vec3(skyFallback), fade);
#else
    shadow = vec3(skyFallback);
#endif
#if defined CLOUD_SHADOWS && defined VOLUMETRIC_CLOUDS
    if (max(shadow.r, max(shadow.g, shadow.b)) > 0.0) shadow *= cloudShadow(playerPos + cameraPosition, lightDirWorld()); // déjà dans l'ombre : inutile
#endif
    // évite les fuites de lumière dans les grottes profondes
    shadow *= saturate(skylight * 8.0);
    return shadow;
}

struct SurfaceData {
    vec3 albedo;      // linéaire
    vec3 viewPos;
    vec3 normal;      // espace vue
    vec2 lightmap;
    float sss;        // 0..1 diffusion sous-surfacique (végétation)
    float emission;   // 0..1
    float ao;
    float smoothness; // 0..1
    float f0;         // réflectance (>0.9 = métal)
};

vec3 shadeSurface(SurfaceData s, float dither) {
    vec3 lightCol = skyLightColor();
    vec3 skyAmb = skyAmbientColor();
    vec3 playerPos = viewToPlayer(s.viewPos);
    vec3 worldN = mat3(gbufferModelViewInverse) * s.normal;
    vec3 V = -normalize(s.viewPos);
    vec3 L = normalize(shadowLightPosition);
    float NdotL = dot(s.normal, L);
    bool foliage = s.sss > 0.01;
    bool metal = s.f0 > 0.9;
    vec3 F0 = metal ? s.albedo : vec3(max(s.f0, 0.02));
    float rough = sqr(1.0 - s.smoothness);

    vec3 direct = vec3(0.0);
    vec3 spec = vec3(0.0);
#if !defined NETHER && !defined END
#ifdef SUBSURFACE_SCATTERING
    // végétation : éclairage "enveloppant" (la lumière traverse les feuilles fines)
    float diffuse = foliage ? mix(saturate(NdotL), saturate((NdotL + 0.5) / 1.5), s.sss) : saturate(NdotL);
#else
    float diffuse = saturate(NdotL);
#endif
    if (diffuse > 0.0 && dot(lightCol, vec3(1.0)) > 1e-5) {
        vec3 shadow = shadowVisibility(playerPos, worldN, NdotL, foliage, s.lightmap.y, dither);
        direct = lightCol * shadow * diffuse;
#ifdef SUBSURFACE_SCATTERING
        if (foliage) {
            // contre-jour : la lumière transmise prend la couleur de la feuille
            float VdotL = dot(normalize(s.viewPos), L);
            float fwd = pow(saturate(VdotL), 5.0) * 1.6 + pow(saturate(VdotL), 1.5) * 0.25;
            direct += lightCol * shadow * s.sss * fwd * (s.albedo * 2.0 + 0.15);
        }
#endif
        if (s.smoothness > 0.02 && NdotL > 0.0) {
            vec3 H = normalize(L + V);
            vec3 F = fresnelSchlick(dot(H, V), F0);
            spec = lightCol * shadow * ggxSpecular(s.normal, V, L, rough) * F * NdotL;
        }
    }
#endif

#if defined NETHER || defined END
    float skyL = 1.0;
#else
    float skyL = s.lightmap.y * s.lightmap.y;
#endif
    float upF = foliage ? 0.85 : 0.62 + 0.38 * worldN.y;
    vec3 ambient = skyAmb * skyL * upF;
    // rebond chaud du sol éclairé sur les faces verticales et inférieures
    ambient += lightCol * vec3(0.9, 0.8, 0.6) * 0.10 * (1.0 - max(worldN.y, 0.0)) * skyL * skyL;

    vec3 block = blockLightColor() * blockLightFalloff(s.lightmap.x) * BLOCKLIGHT_INTENSITY * 1.6;
#ifdef USE_VOXEL_LIGHT
    // lumière colorée propagée (avec repli sur la lumière vanilla aux bords du volume)
    vec4 vl = sampleColoredLight(playerPos + worldN * 0.55);
    if (vl.a > 0.0) {
        // teinte = volume propagé (mélange des sources), intensité = atténuation
        // vanilla (portée et ombres de murs identiques au jeu, pas de "nappe" saturée)
        float vm = max(max(vl.r, vl.g), vl.b);
        if (vm > 1e-3) {
            // saturation renforcée : la source dominante l'emporte sur le mélange
            vec3 hue = pow(vl.rgb / vm, vec3(2.2));
            hue /= max(luma(hue), 0.05) * 1.6;
            hue = min(hue, vec3(1.6));
            vec3 colored = hue * blockLightFalloff(s.lightmap.x) * BLOCKLIGHT_INTENSITY * 1.6;
            block = mix(block, colored, vl.a * smoothstep(0.0, 0.06, vm));
        }
    }
#endif
    vec3 handCol = handLightColor() * blockLightFalloff(handLight(s.viewPos)) * BLOCKLIGHT_INTENSITY * 1.6;
    block = max(block, handCol);
    // un bloc émissif (lave, flamme) ne s'éclaire pas lui-même : sinon il
    // sature en blanc rosé quand l'exposition de nuit monte
    block *= 1.0 - 0.9 * smoothstep(0.0, 0.004, s.emission); // émission déjà réduite par emScale la nuit (min 0,12)
    vec3 minLight = vec3(0.7, 0.8, 1.0) * 0.008 * MIN_LIGHT + vec3(0.35) * nightVision;

    vec3 diffuseLight = direct + (ambient + block + minLight) * s.ao;
    vec3 col = s.albedo * diffuseLight * (metal ? 0.15 : 1.0);

    // reflets du ciel (surfaces lisses / mouillées)
    if (s.smoothness > 0.05) {
        vec3 R = reflect(-V, s.normal);
        vec3 Rw = mat3(gbufferModelViewInverse) * R;
#if defined NETHER || defined END
        vec3 env = skyAmb * 0.5;
#else
        // pluie : ciel couvert diffus, reflet plus sombre (sinon flaques blanches "neigeuses")
        vec3 env = skyFromLut(Rw) * smoothstep(0.4, 0.95, s.lightmap.y) * (1.0 - 0.5 * rainStrength);
#endif
        env += block * 0.15;
        vec3 F = fresnelSchlick(dot(s.normal, V), F0);
        float k = s.smoothness * s.smoothness;
        col = mix(col, env * (metal ? s.albedo * 0.5 + 0.5 : vec3(1.0)), F * k);
    }
    col += spec;
    // émission saturée (albedo^1.6) : lave et flammes gardent leur couleur
    // au lieu de virer au blanc quand l'exposition monte la nuit
    col += pow(s.albedo, vec3(1.6)) * s.emission * EMISSIVE_STRENGTH * 5.0;
    return col;
}
#endif
