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

const vec3 WATER_ABSORB = vec3(0.22, 0.06, 0.045);
const vec3 WATER_SCATTER = vec3(0.012, 0.055, 0.075);

// reflet : SSR + ciel + nuages + halo solaire
vec3 reflection(vec3 viewPos, vec3 N, float skylight, float dither, out float ssrHit) {
    vec3 R = reflect(normalize(viewPos), N);
    vec3 Rw = mat3(gbufferModelViewInverse) * R;
#if defined NETHER || defined END
    vec3 sky = skyAmbientColor() * 0.6;
#else
    vec3 sky = skyFromLut(vec3(Rw.x, abs(Rw.y), Rw.z));
#ifdef VOLUMETRIC_CLOUDS
    vec4 cl = renderCloudsCheap(vec3(Rw.x, abs(Rw.y), Rw.z), skyLightColor(), skyAmbientColor());
    sky = sky * cl.a + cl.rgb;
#endif
#endif
    // pas de ciel dans les grottes
    sky *= smoothstep(0.35, 0.9, skylight);
    sky += skyAmbientColor() * 0.02 + blockLightColor() * blockLightFalloff(lmcoord.x) * 0.1;
    ssrHit = 0.0;
#ifdef WATER_REFLECTIONS
    vec4 ssr = traceSSR(viewPos, R, dither);
    ssrHit = ssr.a;
    sky = mix(sky, ssr.rgb, ssr.a);
#endif
    return sky;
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
#ifdef WATER_WAVES
        if (abs(worldGeoN.y) > 0.5) {
            vec3 wn = waterNormal(vWorldPos.xz);
            float rain = rainStrength * smoothstep(0.85, 0.97, lmcoord.y);
            if (rain > 0.01 && worldGeoN.y > 0.0) {
                wn.xz += rainRipples(vWorldPos.xz) * 0.35 * rain;
                wn = normalize(wn);
            }
            wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), smoothstep(40.0, 160.0, dist)));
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
            vec3 absorb = exp(-ext * thickR / WATER_CLARITY);
            vec3 scatterLight = skyAmb * (skyL * skyL) * 0.9 + lightCol * surfShadow * 0.35
                              + blockLightColor() * blockLightFalloff(lmcoord.x) * 0.3;
            // teinte du biome (eau vanilla par défaut = #3F76E4)
            vec3 biomeTint = clamp(glcolor.rgb / vec3(0.247, 0.463, 0.894), vec3(0.4), vec3(1.8));
            biomeTint /= max(luma(biomeTint), 0.25);
            vec3 scatter = WATER_SCATTER / ext * biomeTint * scatterLight * 0.1 * (1.0 - absorb);
            scatter = mix(vec3(luma(scatter)), scatter, 0.7);
            refracted = behind * absorb + scatter;
        } else {
            // fenêtre de Snell : au-delà de l'angle critique, réflexion totale
            vec3 deep = WATER_SCATTER * (skyAmb * 0.9 + lightCol * 0.3) * 1.2;
            refracted = mix(deep, behind, smoothstep(0.62, 0.72, cosT));
        }

        // --- réflexion ---
        // Fresnel adouci vers celui de la surface plane : pas de creux de vagues
        // qui laissent voir la diffusion cyan au coucher
        float cosG = saturate(dot(geoN, V));
        float F = mix(0.02 + 0.98 * pow(1.0 - cosT, 5.0), 0.02 + 0.98 * pow(1.0 - cosG, 5.0), 0.45);
        vec3 col = refracted;
        if (!underwater) {
            float ssrHit;
            vec3 refl = reflection(vViewPos, N, skyL, dither, ssrHit);
            col = mix(refracted, refl, F);
#if !defined NETHER && !defined END
            float spec = ggxSpecular(N, V, L, 0.06) * F * saturate(dot(N, L));
            float cs = 1.0;
#if defined CLOUD_SHADOWS && defined VOLUMETRIC_CLOUDS
            cs = cloudShadow(vWorldPos, lightDirWorld());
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
            vec3 refl = reflection(vViewPos, N, lmcoord.y, dither, ssrHit) * mix(vec3(1.0), tint, k * 0.6);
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
