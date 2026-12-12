// Brouillards (atmosphère, eau, lave, neige poudreuse, cécité) + lumière volumétrique
#include "/lib/fog.glsl"

#ifdef VSH
out vec2 texcoord;
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D colortex12;
uniform sampler2D depthtex1;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

#if !defined NETHER && !defined END
// Remise à l'échelle guidée par la profondeur : seuls les texels à la même distance comptent
// (pas de halo de brume sur les bords des blocs)
vec4 upsampleVolume(ivec2 px, out bool miss) {
    float zc = linearViewDist(px);
    vec2 p = vec2(px) * 0.5;
    ivec2 i0 = ivec2(floor(p));
    vec2 f = fract(p);
    ivec2 mx = ivec2(vec2(viewWidth, viewHeight) * 0.5) - 1;
    vec4 sum = vec4(0.0); float ws = 0.0;
    vec4 nearest = vec4(0.0, 0.0, 0.0, 1.0); float best = 1e9;
    for (int k = 0; k < 4; k++) {
        ivec2 o = ivec2(k & 1, k >> 1);
        ivec2 q = clamp(i0 + o, ivec2(0), mx);
        vec4 v = texelFetch(colortex12, q, 0);
        float dz = abs(linearViewDist(q * 2) - zc);
        float w = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y) * float(dz < 0.03 * zc + 0.1);
        sum += v * w; ws += w;
        if (dz < best) { best = dz; nearest = v; }
    }
    // aucun texel à la bonne distance (trou dans le feuillage) : à recalculer en pleine résolution
    miss = ws <= 1e-4 && best > 0.1 * zc + 1.0;
    return ws > 1e-4 ? sum / ws : nearest;
}
#endif

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 col = texelFetch(colortex0, px, 0).rgb;
    float depth = texelFetch(depthtex0, px, 0).r;
    bool sky = depth >= 1.0;
    bool hand = depth < HAND_DEPTH;
    vec3 viewPos = screenToView(texcoord, depth);
    vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos);
    float dist = sky ? far * 1.5 : length(viewPos);
    float dither = temporalDither(gl_FragCoord.xy);
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;

    if (isEyeInWater == 1) {
        // ---------------- SOUS L'EAU ----------------
        vec3 lightCol = skyLightColor();
        vec3 skyAmb = skyAmbientColor();
        float d = sky ? 96.0 : dist;
        vec3 scatterLight = skyAmb * (0.25 + 0.75 * eyeSky) * 0.9 + lightCol * 0.3 * eyeSky;
        // plus clair vers la surface, bleu sombre vers le fond
        vec3 fogCol = WATER_SCATTER * scatterLight * 3.2 * mix(0.12, 0.75, smoothstep(-0.6, 0.95, dirW.y));
        col = col * exp(-WATER_ABSORB * d * 1.2 / WATER_CLARITY) + fogCol * (1.0 - exp(-d * 0.12 / WATER_CLARITY));
        // surface vue d'en dessous : rayons prolongés comme derrière elle (pas de limite de couleur sur la ligne d'eau)
        bool surf = texelFetch(depthtex1, px, 0).r > depth + 1e-5;
        if (!hand) col += underwaterRays(dirW, surf ? max(d, 30.0) : d, dither);
        // halo du soleil vu d'en dessous : lobe serré (l'ancien lobe large faisait une grosse tache blanche)
        float muS = dot(dirW, lightDirW());
        col += lightCol * vec3(0.35, 0.8, 1.0) * (phaseHG(muS, 0.85) * 0.03 + phaseHG(muS, 0.3) * 0.015) * eyeSky * (1.0 - exp(-d * 0.2)) * VL_STRENGTH;
    } else if (isEyeInWater == 2) {
        col = mix(col, vec3(1.0, 0.28, 0.04) * 2.0, 1.0 - exp(-dist * 1.5));
    } else if (isEyeInWater == 3) {
        col = mix(col, vec3(0.55, 0.65, 0.8) * (skyAmbientColor() + 0.1), 1.0 - exp(-dist * 0.9));
    } else if (!hand) {
        // ---------------- ATMOSPHÈRE ----------------
#if defined NETHER
        vec3 fogCol = toLinear(fogColor) * 0.55;
        float fog = 1.0 - exp(-dist * 0.010 * FOG_DENSITY);
        fog = max(fog, smoothstep(far * 0.5, far, dist));
        if (!sky) col = mix(col, fogCol, fog);
#elif defined END
        vec3 fogCol = vec3(0.04, 0.025, 0.06);
        float fog = 1.0 - exp(-dist * 0.003 * FOG_DENSITY);
#ifdef BORDER_FOG
        fog = max(fog, smoothstep(far * 0.6, far, dist));
#endif
        if (!sky) col = mix(col, fogCol, fog);
#else
        // brume + rayons de lumière (les nuages et le ciel sont aussi voilés au loin)
        float pixelSky = sky ? 1.0 : unpackLightmap(texelFetch(colortex1, px, 0).z).y;
        // dans les grottes, la brume s'assombrit (lumière du ciel du pixel) ; mais vue de dehors,
        // l'air entre la caméra et l'entrée est éclairé : la brume voile aussi les grottes lointaines
        float caveF = mix(0.05, 1.0, smoothstep(0.0, 0.7, max(pixelSky, eyeSky * smoothstep(16.0, 64.0, dist))));
        float border;
        float volDist = volumeDistance(sky, dist, dirW, viewPos, border);
        // bord de la distance de rendu : le terrain devient exactement un pixel de ciel
        // (même couleur de fond, même brume), la fin du monde ne se voit plus
        if (border > 0.0) col = mix(col, skyFromLut(dirW) * caveF, border);
        bool miss;
        vec4 vol = upsampleVolume(px, miss);
        // sinon points sombres dans la brume (terrain lointain vu à travers les feuilles proches)
        if (miss) vol = atmosphereVolume(dirW, volDist, dither, sky);
        col = col * vol.a + vol.rgb * caveF;
        // brume de jour épaisse (façon Bliss) : couche basse gris-bleu qui voile le terrain
        // à moyenne distance ; couleur désaturée qui reste bleue au couchant ; nuit inchangée
        float sunH = normalize(mat3(gbufferModelViewInverse) * sunPosition).y;
        float dayF = smoothstep(-0.05, 0.1, sunH);
        if (dayF > 0.0) {
            float L = clamp(far, 96.0, 256.0) * 0.65;
            float hAvg = cameraPosition.y + dirW.y * min(dist, far) * 0.5;
            float dens = exp(-max(hAvg - 72.0, 0.0) / 45.0);
            float f = (1.0 - exp(-pow(min(dist, far * 1.2) / L, 1.6) * dens)) * dayF * (1.0 - 0.5 * rainStrength);
            // ciel : seulement la bande d'horizon (les nuages restent visibles)
            if (sky) f *= 1.0 - smoothstep(0.0, 0.18, dirW.y);
            vec3 hz = skyFromLut(normalize(vec3(dirW.x, 0.04, dirW.z)));
            vec3 fogC = mix(vec3(dot(hz, vec3(0.2126, 0.7152, 0.0722))), hz, 0.25) * vec3(0.88, 0.99, 1.08); // gris-bleu acier, peu saturé
            col = mix(col, fogC * caveF, f * 0.8);
        }
#endif
    }

    // cécité / effet d'obscurité (Warden)
    float dark = blindness * 0.8 + darknessFactor * 0.35;
    if (dark > 0.0) col *= exp(-dist * dark);

    outColor = vec4(max(col, vec3(0.0)), 1.0);
}
#endif
