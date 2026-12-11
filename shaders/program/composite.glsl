// Brouillards (atmosphère, eau, lave, neige poudreuse, cécité) + lumière volumétrique
#define SHADOW_SAMPLERS
#include "/lib/common.glsl"
#include "/lib/taa.glsl"
#include "/lib/shadows.glsl"
#include "/lib/skydata.glsl"
#include "/lib/clouds.glsl"

#ifdef VSH
out vec2 texcoord;
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D depthtex0;
uniform float darknessFactor;

in vec2 texcoord;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

const vec3 WATER_ABSORB = vec3(0.30, 0.085, 0.065);
const vec3 WATER_SCATTER = vec3(0.012, 0.055, 0.075);

vec3 lightDirW() { return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition); }

// Densité du brouillard atmosphérique (par bloc) à la position monde wp
// - voile d'altitude permanent, plus épais au lever / coucher et sous la pluie
// - brume matinale au ras du sol, irrégulière (bruit), qui se lève dans la journée
float fogDensity(vec3 wp, float morning) {
    float h = wp.y - 63.0;
    // voile de jour léger mais visible : les lointains bleuissent (plus discret que Bliss)
    float haze = exp(-max(h, 0.0) / 90.0) * (0.0008 + 0.0012 * morning);
    float mist = 0.0;
    if (morning > 0.01 && h < 40.0) {
        vec2 q = wrapWorld(wp.xz) * 0.012 + frameTimeCounter * 0.004;
        float n = valueNoise(q) * 0.65 + valueNoise(q * 2.7 + 5.1) * 0.35;
        mist = exp(-max(h, 0.0) / 9.0) * smoothstep(0.35, 0.75, n) * 0.018 * morning;
    }
    float rain = exp(-max(h, 0.0) / 120.0) * 0.006 * rainStrength;
    return (haze + mist + rain) * FOG_DENSITY;
}

// Marche dans le volume : lumière du soleil (ombrée par la carte d'ombre et les
// nuages) + lumière du ciel. Renvoie (diffusion, transmittance moyenne)
vec4 atmosphereVolume(vec3 dirW, float dist, float dither, bool sky) {
    vec3 lightCol = skyLightColor();
    vec3 skyAmb = skyAmbientColor();
    vec3 Lw = lightDirW();
    float mu = dot(dirW, Lw);
    float sunH = normalize(mat3(gbufferModelViewInverse) * sunPosition).y;
    // matin / soir (et un peu la nuit) : brume
    float morning = 1.0 - smoothstep(0.08, 0.45, abs(sunH));
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;
    float maxD = min(dist, 420.0);
    int steps = VL_STEPS;
    // pas plus courts près de la caméra (distribution quadratique)
    vec3 start = gbufferModelViewInverse[3].xyz;
    float phaseSun = phaseHG(mu, 0.72) * 0.55 + phaseHG(mu, -0.25) * 0.15 + 0.30 / (4.0 * PI);
    // la nuit, rayons de lune très discrets (lune au zénith = colonnes verticales)
    float nightVL = VL_STRENGTH * 1.4 * mix(0.2, 1.0, smoothstep(-0.05, 0.12, sunH));
    // la brume diffuse la lumière du ciel : sa couleur suit le ciel d'horizon
    // (bleuté le jour, orangé au couchant), pas un gris uniforme
    vec3 hz = skyFromLut(normalize(vec3(dirW.x, max(dirW.y, 0.0) + 0.03, dirW.z)));
    vec3 ambF = mix(skyAmb * 0.09, hz * 0.75, 0.8);
    vec3 S = vec3(0.0);
    float T = 1.0;
    float tPrev = 0.0;
    float cs = 1.0;
    for (int i = 0; i < steps; i++) {
        float f = (float(i) + dither) / float(steps);
        float t = f * f * maxD;
        float dt = t - tPrev;
        tPrev = t;
        vec3 p = start + dirW * t;
        vec3 wp = p + cameraPosition;
        float sigma = fogDensity(wp, morning);
        if (sigma < 1e-6) continue;
        vec3 vis = vec3(1.0);
#if defined VOLUMETRIC_LIGHT && defined SHADOWS
        if (t < shadowDistance * 0.95) vis = getShadowFast(p);
        else vis = vec3(eyeSky);
#endif
#if defined CLOUD_SHADOWS && defined VOLUMETRIC_CLOUDS
        // l'ombre des nuages varie lentement le long du rayon : un pas sur deux suffit (moitié du coût)
        if ((i & 1) == 0) cs = cloudShadow(wp, Lw);
        vis *= cs;
#endif
        vec3 Li = lightCol * vis * phaseSun * nightVL + ambF;
        float a = exp(-sigma * dt);
        S += T * Li * (1.0 - a);
        T *= a;
    }
    // reste du trajet (au-delà de 420 blocs) : brume uniforme
    if (dist > maxD) {
        vec3 wp = start + dirW * maxD + cameraPosition;
        float sigma = fogDensity(wp, morning) * 0.6;
        float a = exp(-sigma * (dist - maxD));
        S += T * (lightCol * phaseSun * 0.6 * nightVL / (VL_STRENGTH * 1.4) + hz * 0.9) * (1.0 - a);
        T *= a;
    }
    // sous terre : pas de rayons de soleil
    S *= mix(0.08, 1.0, eyeSky);
    return vec4(S, T);
}

// Rayons sous l'eau : marche dans la carte d'ombre
vec3 underwaterRays(vec3 dirW, float dist, float dither) {
#if defined VOLUMETRIC_LIGHT && defined SHADOWS && !defined NETHER && !defined END
    vec3 lightCol = skyLightColor();
    if (dot(lightCol, vec3(1.0)) < 1e-4) return vec3(0.0);
    // regard vers la surface : colonne prolongée (le faisceau descend de toute la surface visible)
    float maxD = min(dirW.y > 0.2 ? max(dist, 18.0) : dist, 48.0);
    float stepLen = maxD / float(VL_STEPS);
    float mu = dot(dirW, lightDirW());
    vec3 start = gbufferModelViewInverse[3].xyz;
    vec3 sum = vec3(0.0);
    vec3 Lw = lightDirW();
    float invLy = 1.0 / max(Lw.y, 0.15);
    for (int i = 0; i < VL_STEPS; i++) {
        vec3 p = start + dirW * ((float(i) + dither) * stepLen);
        // puits de lumière : motif large projeté le long du soleil (les caustiques
        // fines de la carte d'ombre se moyennent sur des pas de plusieurs blocs)
        vec2 q = wrapWorld(p.xz + cameraPosition.xz - Lw.xz * ((p.y + cameraPosition.y) * invLy));
        float n = valueNoise(q * 0.16 + frameTimeCounter * vec2(0.05, 0.03)) * 0.65
                + valueNoise(q * 0.41 - frameTimeCounter * vec2(0.04, 0.07)) * 0.35;
        float shaft = 0.1 + 3.2 * smoothstep(0.6, 0.8, n);
        sum += vec3(getShadowOpaque(p) * shaft * exp(-float(i) * stepLen * 0.06));
    }
    // vers la surface la colonne d'eau est courte : on garde des puits lisibles
    sum *= stepLen * mix(3.0, 1.0, smoothstep(6.0, 30.0, maxD));
    float phase = phaseHG(mu, 0.55) * 0.5 + phaseHG(mu, 0.25) * 0.3 + 0.2 / (4.0 * PI);
    return lightCol * vec3(0.25, 0.75, 1.0) * phase * sum * 0.09 * VL_STRENGTH;
#else
    return vec3(0.0);
#endif
}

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
        vec3 fogCol = WATER_SCATTER * scatterLight * 5.0 * mix(0.1, 1.1, smoothstep(-0.6, 0.95, dirW.y));
        col = col * exp(-WATER_ABSORB * d * 1.2 / WATER_CLARITY) + fogCol * (1.0 - exp(-d * 0.12 / WATER_CLARITY));
        if (!hand) col += underwaterRays(dirW, d, dither);
        // halo du soleil vu d'en dessous (diffusion vers l'avant) : éventail lumineux vers la surface
        float muS = dot(dirW, lightDirW());
        col += lightCol * vec3(0.35, 0.8, 1.0) * (phaseHG(muS, 0.8) * 0.035 + phaseHG(muS, 0.3) * 0.05) * eyeSky * (1.0 - exp(-d * 0.2)) * VL_STRENGTH;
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
        // dans les grottes, la brume s'assombrit (lumière du ciel du pixel)
        float caveF = mix(0.05, 1.0, smoothstep(0.0, 0.7, pixelSky));
        // le ciel contient déjà sa diffusion : on ne le voile que sur une distance
        // comparable au terrain, pour que l'horizon et le bord du monde se fondent
        // vers le haut, presque pas de voile : ciel bleu profond, couchant coloré
        float skyFogDist = max(far * 0.8, 220.0) * (1.0 - 0.9 * smoothstep(0.02, 0.3, dirW.y));
        float volDist = sky ? skyFogDist : dist;
#ifdef BORDER_FOG
        // bord de la distance de rendu : le terrain devient exactement un pixel de ciel
        // (même couleur de fond, même brume), la fin du monde ne se voit plus
        if (!sky) {
            // seuls les ~15 % derniers de la distance de rendu, et jamais totalement :
            // une île en limite reste visible, voilée, comme dans les références
            float border = smoothstep(far * 0.93, far + 8.0, length(viewToPlayer(viewPos).xz));
            border *= border * (3.0 - 2.0 * border) * 0.8;
            col = mix(col, skyFromLut(dirW) * caveF, border);
            volDist = mix(dist, skyFogDist, border);
        }
#endif
        vec4 vol = atmosphereVolume(dirW, volDist, dither, sky);
        col = col * vol.a + vol.rgb * caveF;
#endif
    }

    // cécité / effet d'obscurité (Warden)
    float dark = blindness * 0.8 + darknessFactor * 0.35;
    if (dark > 0.0) col *= exp(-dist * dark);

    outColor = vec4(max(col, vec3(0.0)), 1.0);
}
#endif
