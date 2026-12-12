// Eau et blocs translucides (verre teinté, glace, slime, miel, portail du Nether)
// L'eau est rendue entièrement ici (réfraction, absorption, reflets), ce qui
// garantit un résultat correct à travers les vitres teintées dans les deux sens.
#define SHADOW_SAMPLERS
#include "/lib/common.glsl"
#include "/lib/taa.glsl"
#include "/lib/materials.glsl"
#include "/lib/lighting.glsl"
#include "/lib/water.glsl"
#include "/lib/ssr.glsl"

#ifdef VSH
in vec4 mc_Entity;
out vec2 texcoord;
out vec2 lmcoord;
out vec4 glcolor;
out vec3 vNormal;
out vec3 vViewPos;
out vec3 vWorldPos;
flat out int blockId;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = cleanLightmap((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    glcolor = gl_Color;
    vNormal = normalize(gl_NormalMatrix * gl_Normal);
    blockId = int(mc_Entity.x + 0.5);
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vViewPos = viewPos.xyz;
    vWorldPos = (gbufferModelViewInverse * viewPos).xyz + cameraPosition;
    gl_Position = gl_ProjectionMatrix * viewPos;
    applyTAAJitter(gl_Position);
}
#endif

#ifdef FSH
uniform sampler2D gtexture;

in vec2 texcoord;
in vec2 lmcoord;
in vec4 glcolor;
in vec3 vNormal;
in vec3 vViewPos;
in vec3 vWorldPos;
flat in int blockId;

/* RENDERTARGETS: 0,1 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outLight; // lumière de la surface (pour le brouillard)

const vec3 WATER_ABSORB = vec3(0.30, 0.080, 0.038);
const vec3 WATER_SCATTER = vec3(0.010, 0.046, 0.085);

// couleur limite du brouillard sous-marin dans la direction de vue (même formule que composite)
vec3 underwaterFogColor(vec3 dirView) {
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;
    vec3 scatterLight = skyAmbientColor() * (0.25 + 0.75 * eyeSky) * 0.9 + skyLightColor() * 0.3 * eyeSky;
    float dy = (mat3(gbufferModelViewInverse) * dirView).y;
    return WATER_SCATTER * scatterLight * 3.2 * mix(0.12, 0.75, smoothstep(-0.6, 0.95, dy));
}

// reflet : SSR + ciel + nuages + halo solaire
vec3 reflection(vec3 viewPos, vec3 N, float skylight, float dither, out float ssrHit, bool fullClouds) {
    vec3 R = reflect(normalize(viewPos), N);
    vec3 Rw = mat3(gbufferModelViewInverse) * R;
    ssrHit = 0.0;
    vec4 ssr = vec4(0.0);
#ifdef WATER_REFLECTIONS
    // SSR d'abord : s'il couvre tout le reflet, le ciel et les nuages sont inutiles
    ssr = traceSSR(viewPos, R, dither);
    ssrHit = ssr.a;
#endif
    float skyVis = smoothstep(0.35, 0.9, skylight); // pas de ciel dans les grottes
    vec3 sky = vec3(0.0);
    if (ssr.a < 0.999 && skyVis > 0.0) {
#if defined NETHER || defined END
        sky = skyAmbientColor() * 0.6;
#else
        sky = skyFromLut(vec3(Rw.x, abs(Rw.y), Rw.z));
#ifdef VOLUMETRIC_CLOUDS
        vec3 Rs = normalize(vec3(Rw.x, max(abs(Rw.y), 0.02), Rw.z));
        vec4 cl;
#ifdef WATER_CLOUD_REFLECTIONS
        // eau : vrais nuages volumétriques dans le reflet (peu de pas, le reflet est flou)
        // tramage fixe : 10 pas tramés laissaient des pixels sombres isolés (petits carrés sur l'eau après TAA)
        if (fullClouds) cl = renderClouds(Rs, lightDirWorld(), skyLightColor(), skyAmbientColor(), 0.5, 10, 1e9);
        else
#endif
        cl = renderCloudsCheap(Rs, skyLightColor(), skyAmbientColor());
        sky = sky * cl.a + cl.rgb;
#endif
#endif
        sky *= skyVis;
    }
    sky += skyAmbientColor() * 0.02 + blockLightColor() * blockLightFalloff(lmcoord.x) * 0.1;
    return mix(sky, ssr.rgb, ssr.a);
}

void main() {
    vec2 uv = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
    float dither = temporalDither(gl_FragCoord.xy);
    vec3 V = -normalize(vViewPos);
    vec3 L = normalize(shadowLightPosition);
    vec3 lightCol = skyLightColor();
    vec3 skyAmb = skyAmbientColor();
    vec3 playerPos = vWorldPos - cameraPosition;
    float dist = length(vViewPos);

    if (blockId == ID_WATER) {
        // ---------------- EAU ----------------
        vec3 geoN = normalize(vNormal);
        if (dot(geoN, V) < 0.0) geoN = -geoN; // face tournée vers la caméra
        vec3 worldGeoN = mat3(gbufferModelViewInverse) * geoN;
        vec3 Nw = worldGeoN;
        float crest = 0.0;
#ifdef WATER_WAVES
        if (abs(worldGeoN.y) > 0.5) {
            vec4 wnh = waterNormalH(vWorldPos.xz, dist);
            vec3 wn = wnh.xyz;
            crest = wnh.w * (1.0 - smoothstep(40.0, 160.0, dist));
            float rain = rainStrength * smoothstep(0.85, 0.97, lmcoord.y);
            if (rain > 0.01 && worldGeoN.y > 0.0) {
                wn.xz += rainRipples(vWorldPos.xz) * 0.35 * rain;
                wn = normalize(wn);
            }
            // au loin les vagues s'aplanissent sans disparaître : scintillement argenté vers l'horizon
            wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), 0.7 * smoothstep(40.0, 160.0, dist)));
            Nw = worldGeoN.y > 0.0 ? wn : vec3(wn.x, -wn.y, wn.z);
        }
#endif
        vec3 N = mat3(gbufferModelView) * Nw;
        bool underwater = isEyeInWater == 1;
        if (dot(N, V) < 0.02) N = normalize(N - V * (dot(N, V) - 0.02));
        float cosT = saturate(dot(N, V));

        // --- réfraction ---
        float d1 = fetchDepth1(uv);
        vec3 view1 = screenToView(uv, d1);
        float thick = d1 >= 1.0 ? 256.0 : length(view1 - vViewPos);
        vec2 refrUV = uv;
#ifdef WATER_REFRACTION
        vec3 flatN = geoN;
        vec2 offs = (N - flatN).xy * 0.35 * saturate(thick * 0.25) / max(dist * 0.08, 1.0);
        vec2 cand = clamp(uv + offs, vec2(0.001), vec2(0.999));
        float dc = fetchDepth1(cand);
        if (dc > gl_FragCoord.z) refrUV = cand;
#endif
        float dr = fetchDepth1(refrUV);
        vec3 behind = texture(colortex6, refrUV).rgb;
        float thickR = dr >= 1.0 ? 256.0 : length(screenToView(refrUV, dr) - vViewPos);

        vec3 refracted;
        float skyL = lmcoord.y;
        float surfShadow = 1.0;
#if !defined NETHER && !defined END && defined SHADOWS
        surfShadow = getShadowOpaque(playerPos + mat3(gbufferModelViewInverse) * geoN * 0.05);
#endif
        if (!underwater) {
            // milieu absorbant + diffusant : albédo de diffusion faible, l'eau profonde
            // est sombre et le fond reste visible en eau peu profonde
            vec3 ext = WATER_ABSORB + WATER_SCATTER;
            // eau très peu profonde plus claire (sable lumineux au rivage)
            vec3 absorb = exp(-ext * thickR * mix(0.55, 1.0, smoothstep(0.5, 4.0, thickR)) / WATER_CLARITY);
            vec3 scatterLight = skyAmb * (skyL * skyL) * 0.9 + lightCol * surfShadow * 0.35
                              + blockLightColor() * blockLightFalloff(lmcoord.x) * 0.3;
            // teinte du biome (eau vanilla par défaut = #3F76E4)
            vec3 biomeTint = clamp(glcolor.rgb / vec3(0.247, 0.463, 0.894), vec3(0.4), vec3(1.8));
            biomeTint /= max(luma(biomeTint), 0.25);
            vec3 scatter = WATER_SCATTER / ext * biomeTint * scatterLight * 0.18 * (1.0 - absorb);
            scatter = mix(vec3(luma(scatter)), scatter, 0.6); // un peu plus trouble, bleu moins saturé
            // soleil bas : la diffusion prend la teinte de la lumière (pas de tache cyan au couchant)
            vec3 sunHue = lightCol / max(luma(lightCol), 1e-4);
            float lowSun = 1.0 - smoothstep(0.08, 0.35, lightDirWorld().y);
            scatter *= mix(vec3(1.0), sunHue, 0.6 * lowSun);
            // contre-jour au couchant : le reflet domine, la diffusion s'efface
            scatter *= 1.0 - 0.6 * lowSun * saturate(dot(-V, L));
            refracted = behind * absorb + scatter;
        } else {
            // fenêtre de Snell : au-delà de l'angle critique, réflexion totale
            refracted = mix(underwaterFogColor(-V), behind, smoothstep(0.62, 0.72, cosT));
        }

        // --- lumière à travers les crêtes (contre-jour) et écume du rivage ---
        if (!underwater && worldGeoN.y > 0.5) {
            vec3 Vw = mat3(gbufferModelViewInverse) * V;
            vec3 Lw = lightDirWorld();
            vec3 ext = WATER_ABSORB + WATER_SCATTER;
            float back = pow(saturate(dot(-Vw, Lw) * 0.5 + 0.5), 4.0) * saturate(Lw.y * 4.0);
            float tipF = smoothstep(0.35, 0.9, crest);
            refracted += WATER_SCATTER / ext * lightCol * surfShadow * back * tipF * 0.35;
#ifdef WATER_FOAM
            // profondeur verticale sous la surface
            float bottomY = (gbufferModelViewInverse * vec4(screenToView(refrUV, dr), 1.0)).y + cameraPosition.y;
            float depthV = dr >= 1.0 ? 99.0 : vWorldPos.y - bottomY;
            vec2 fp = wrapWorld(vWorldPos.xz);
            float fn = valueNoise(fp * 1.7 + frameTimeCounter * vec2(0.13, 0.07)) * 0.6
                     + valueNoise(fp * 4.3 - frameTimeCounter * vec2(0.05, 0.11)) * 0.4;
            float foam = smoothstep(0.2, 0.0, depthV) * smoothstep(0.5, 0.75, fn + (0.2 - depthV));
            vec3 foamLight = skyAmb * skyL * 0.8 + lightCol * surfShadow * saturate(Lw.y) * 0.9;
            refracted = mix(refracted, foamLight * 0.8, foam * 0.5);
#endif
        }

        // --- réflexion ---
        // Fresnel adouci vers celui de la surface plane : pas de creux de vagues
        // qui laissent voir la diffusion cyan au coucher
        float cosG = saturate(dot(geoN, V));
        float F = mix(0.02 + 0.98 * pow(1.0 - cosT, 5.0), 0.02 + 0.98 * pow(1.0 - cosG, 5.0), 0.45);
        // regard rasant au large : surface argentée qui rejoint le ciel à l'horizon
        F = max(F, smoothstep(0.5, 0.0, cosG) * 0.92);
        vec3 col = refracted;
        if (underwater) {
            // vu d'en dessous : hors de la fenêtre de Snell (~48°), réflexion totale -> eau sombre, pas de ciel blanc
            float window = smoothstep(0.65, 0.70, cosT); // bord du cône de Snell plus net
            // hors fenêtre : exactement la couleur du brouillard sous-marin (aucune limite de couleur visible)
            col = mix(underwaterFogColor(-V), refracted * vec3(0.6, 0.75, 0.85), window); // ciel vu à travers l'eau : plus sombre et plus bleu
        } else {
            float ssrHit;
            vec3 refl = reflection(vViewPos, N, skyL, dither, ssrHit, true);
            refl = mix(vec3(luma(refl)), refl, 0.78); // reflet du ciel un peu moins saturé : océan moins "bleu vif"
            col = mix(refracted, refl, F);
#if !defined NETHER && !defined END
            // au loin, les vagues sous le pixel élargissent le reflet : traînée de soleil scintillante
            float rFar = smoothstep(15.0, 220.0, dist);
            float spec = (ggxSpecular(N, V, L, mix(0.035, 0.09, rFar)) + ggxSpecular(N, V, L, mix(0.12, 0.22, rFar)) * 0.5 + ggxSpecular(N, V, L, 0.35) * 0.25) * F * saturate(dot(N, L));
            spec *= 1.0 + 1.5 * (1.0 - smoothstep(0.05, 0.3, lightDirWorld().y)); // soleil bas : traînée dorée plus marquée
            float cs = 1.0;
#if defined CLOUD_SHADOWS && defined VOLUMETRIC_CLOUDS
            if (spec * surfShadow > 0.0) cs = cloudShadow(vWorldPos, lightDirWorld()); // pas de reflet : inutile
#endif
            col += lightCol * spec * surfShadow * cs * (1.0 - ssrHit * 0.8) * (1.0 - rainStrength) * smoothstep(0.3, 0.9, skyL);
#endif
        }
        outColor = vec4(col, 1.0);
        outLight = vec4(encodeNormal(N), packLightmap(lmcoord), 1.0);
    } else {
        // ---------------- VERRE & AUTRES TRANSLUCIDES ----------------
        vec4 albedo = texture(gtexture, texcoord) * vec4(glcolor.rgb, 1.0); // alpha = AO (separateAo)
        if (albedo.a < 0.004) discard;
        float sssDummy, emission;
        getMaterial(blockId, albedo.rgb, sssDummy, emission);

        vec3 N = normalize(vNormal);
        if (dot(N, V) < 0.0) N = -N;
        SurfaceData s;
        s.albedo = toLinear(albedo.rgb);
        s.viewPos = vViewPos;
        s.normal = N;
        s.lightmap = lmcoord;
        s.sss = 0.0;
        s.emission = emission;
        s.ao = 1.0;
        s.smoothness = 0.0;
        s.f0 = 0.04;
        vec3 lit = shadeSurface(s, dither);

        float a = albedo.a;
        if (blockId == ID_GLASS) {
            // ---- verre teinté : vrai filtre coloré + reflets ----
            float cosT = saturate(dot(N, V));
            float F = 0.04 + 0.96 * pow(1.0 - cosT, 5.0);
            vec3 tint = s.albedo / max(max(s.albedo.r, max(s.albedo.g, s.albedo.b)), 1e-3);
            // transmittance par canal : plus le texel est opaque, plus la couleur filtre
            float k = saturate(a * 1.5);
            vec3 T = mix(vec3(1.0), tint * 0.92, k) * (1.0 - F);
            float ssrHit;
            vec3 refl = reflection(vViewPos, N, lmcoord.y, dither, ssrHit, false) * mix(vec3(1.0), tint, k * 0.6);
            vec3 E = refl * F + lit * a * 0.12; // reflet + léger voile éclairé (poussière)
#if !defined NETHER && !defined END
            vec3 Lg = normalize(shadowLightPosition);
            float sunSpec = ggxSpecular(N, V, Lg, 0.05) * saturate(dot(N, Lg)) * F;
            E += skyLightColor() * mix(vec3(1.0), tint, k * 0.5) * sunSpec * (1.0 - rainStrength)
               * smoothstep(0.3, 0.9, lmcoord.y) * getShadowOpaque(viewToPlayer(vViewPos)) * 0.5;
#endif
            // sortie : dst * (1 - alpha) + src * alpha = scène * T + E (quand dst = scène opaque).
            // alpha = 1 - min(T) : seule la part "uniforme" du filtre passe par le mélange,
            // la part colorée vient de la copie opaque (colortex6). Un translucide situé
            // derrière garde ainsi au moins min(T) de sa contribution.
            float minT = min(T.r, min(T.g, T.b));
            float alphaOut = saturate(1.0 - minT);
            vec3 behind = texture(colortex6, gl_FragCoord.xy / vec2(viewWidth, viewHeight)).rgb;
            vec3 src = behind * (T - minT) + E;
            outColor = alphaOut > 1e-3 ? vec4(src / alphaOut, alphaOut) : vec4(0.0);
        } else {
            // autres translucides : mélange alpha classique
            outColor = vec4(lit, a);
        }
        outLight = vec4(encodeNormal(N), packLightmap(lmcoord), 1.0);
    }
}
#endif
