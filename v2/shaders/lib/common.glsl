// Papillon Shaders - uniformes, outils, ciel stylisé (partagé par tous les programmes)
#ifndef COMMON_GLSL
#define COMMON_GLSL
#include "/lib/settings.glsl"

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform vec3 cameraPosition;
uniform vec3 fogColor;
uniform float frameTimeCounter;
uniform int frameCounter;
uniform float rainStrength;
uniform float rainBiome; // 1 il pleut ici, 0 il neige ou biome sec (défini dans shaders.properties)
uniform float viewWidth;
uniform float viewHeight;
uniform float near;
uniform float far;
uniform float blindness;
uniform float darknessFactor;
uniform float nightVision;
uniform int isEyeInWater;
uniform int moonPhase;
uniform ivec2 eyeBrightnessSmooth;

const float PI = 3.14159265;

float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec2 saturate(vec2 x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
vec3 toLinear(vec3 c) { return c * c * (c * 0.2 + 0.8); }

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
               mix(hash12(i + vec2(0.0, 1.0)), hash12(i + 1.0), f.x), f.y);
}
float fbm(vec2 p, int oct) {
    float s = 0.0, a = 0.5;
    for (int i = 0; i < oct; i++) {
        s += a * vnoise(p);
        p = mat2(1.6, 1.2, -1.2, 1.6) * p + 7.3;
        a *= 0.5;
    }
    return s;
}

// décalage de l'image d'une fraction de pixel, différent à chaque image (suite de Halton 2,3) : le TAA en fait la moyenne
vec2 taaJitter() {
#ifdef TAA
    const vec2 h[8] = vec2[8](vec2(0.5, 0.333), vec2(0.25, 0.667), vec2(0.75, 0.111), vec2(0.125, 0.444),
                              vec2(0.625, 0.778), vec2(0.375, 0.222), vec2(0.875, 0.556), vec2(0.0625, 0.889));
    return (h[frameCounter % 8] - 0.5) * 2.0 / vec2(viewWidth, viewHeight);
#else
    return vec2(0.0);
#endif
}
// bruit qui change à chaque image seulement si le TAA le moyenne
float temporal(float n) {
#ifdef TAA
    return fract(n + float(frameCounter % 64) * 0.61803399);
#else
    return n;
#endif
}

// échantillons en spirale (angle d'or), tournés par pixel : l'angle de chaque point est connu à la compilation, un seul sinus par pixel
mat2 turn(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }
vec2 golden(int i, float a0) { float a = float(i) * 2.39996 + a0; return vec2(cos(a), sin(a)); }

vec3 sunDirW() { return normalize(mat3(gbufferModelViewInverse) * sunPosition); }
vec3 lightDirW() { return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition); }

// moments de la journée (hauteur du soleil)
float dayF(float sunH)    { return smoothstep(-0.06, 0.16, sunH); }
float nightF(float sunH)  { return 1.0 - smoothstep(-0.16, 0.0, sunH); }
float goldenF(float sunH) { return 1.0 - smoothstep(0.0, 0.32, abs(sunH - 0.05)); }

// exposition fixe selon l'heure, partagée : final.glsl l'applique, shade() la compense pour les torches
float timeExposure(float sunH) { return mix(1.3, 0.22, smoothstep(-0.14, 0.0, sunH)) * mix(1.0, 1.25, goldenF(sunH)); }

// lumière directe (soleil doré au ras de l'horizon, lune froide)
vec3 sunLight(float sunH) {
    vec3 c = mix(vec3(1.0, 0.56, 0.22), vec3(1.0, 0.90, 0.76), smoothstep(0.0, 0.4, sunH));
    return c * 3.2 * (1.0 + 0.25 * goldenF(sunH)) * smoothstep(-0.04, 0.08, sunH) * (1.0 - 0.75 * rainStrength);
}
vec3 moonLight(float sunH) {
    return vec3(0.30, 0.46, 0.95) * 0.11 * smoothstep(0.0, -0.12, sunH) * (1.0 - 0.6 * rainStrength);
}
vec3 directLight(float sunH) { return sunH > 0.0 ? sunLight(sunH) : moonLight(sunH); }

#ifdef NETHER
// brume du Nether, commune au terrain et au fond : l'air rougeoie vers la mer de lave, sauf dans les biomes bleus ou gris
vec3 netherFog(vec3 dir, float dist) {
    vec3 fc = toLinear(fogColor) * 0.6;
    float red = smoothstep(0.0, 0.5, (fogColor.r - max(fogColor.g, fogColor.b)) / max(fogColor.r, 1e-3));
    return mix(fc, vec3(0.55, 0.13, 0.05) * (0.15 + luma(fc)), 0.45 * red * smoothstep(70.0, 28.0, cameraPosition.y + dir.y * min(dist, 56.0)));
}
#endif

#ifdef END
// lueur de fond de l'End, commune au ciel, à la brume et aux reflets : violette d'un côté, bleu-vert de l'autre, vide presque noir dessous
vec3 endHaze(vec3 dir) {
    float side = smoothstep(-0.7, 0.7, dot(dir.xz, vec2(0.8, 0.6)));
    vec3 hor = mix(vec3(0.115, 0.034, 0.165), vec3(0.022, 0.085, 0.115), side);
    vec3 c = mix(vec3(0.012, 0.007, 0.030), hor, exp(-max(dir.y, 0.0) * 4.5));
    // le vide respire lentement
    return mix(c, vec3(0.016, 0.005, 0.030) * (1.0 + 0.35 * sin(frameTimeCounter * 0.5)), smoothstep(0.0, 0.55, -dir.y));
}
#endif

// lumière du ciel (remplissage) : bleu le jour, pêche au couchant, indigo la nuit
vec3 skyAmbient(float sunH) {
    vec3 c = mix(vec3(0.024, 0.044, 0.090), vec3(0.30, 0.365, 0.43), dayF(sunH)); // même clarté, ombres bleu doux
    c = mix(c, vec3(0.75, 0.46, 0.12), goldenF(sunH) * 0.9);
    return mix(c, vec3(luma(c)) * mix(0.75, 1.5, dayF(sunH)), rainStrength * 0.8); // couvert : lumière grise venue de tout le ciel
}

// Ciel : dégradé pastel analytique, halo doré autour du soleil
vec3 skyGradient(vec3 dir, vec3 sunW) {
#ifdef END
    return endHaze(dir); // pas de ciel bleu dans les reflets de l'End
#endif
    float sunH = sunW.y;
    float d = dayF(sunH), g = goldenF(sunH);
    vec3 zen = mix(vec3(0.006, 0.010, 0.030), vec3(0.10, 0.28, 0.78), d);
    vec3 hor = mix(vec3(0.020, 0.050, 0.075), vec3(0.55, 0.72, 0.95), d);
    zen = mix(zen, vec3(0.22, 0.20, 0.52), g * 0.75);
    hor = mix(hor, vec3(1.30, 0.58, 0.40), g);
    float up = max(dir.y, 0.0);
    vec3 col = mix(zen, hor, pow(1.0 - up, 3.5));
    // sous l'horizon : on prolonge l'horizon en l'assombrissant
    col = mix(col, hor * 0.4, smoothstep(0.0, 0.5, -dir.y));
    // halo : large et chaud au couchant, serré à midi
    float mu = max(dot(dir, sunW), 0.0);
    float halo = pow(mu, 6.0) * (0.25 + 1.4 * g) + pow(mu, 48.0) * 0.8;
    col += mix(vec3(0.95, 0.82, 0.62), vec3(1.0, 0.55, 0.28), g) * halo * smoothstep(-0.12, 0.02, sunH) * (1.0 - 0.8 * rainStrength);
    // halo lunaire bleuté
    col += vec3(0.25, 0.4, 0.8) * pow(max(dot(dir, -sunW), 0.0), 24.0) * 0.08 * nightF(sunH);
    return mix(col, vec3(luma(col)) * mix(0.65, 0.95, d), rainStrength * 0.75);
}

// ciel vu en direct et brume : bande lumineuse au ras de l'horizon, de jour et par beau temps,
// crème vers le soleil, bleu doux à l'opposé. Les reflets gardent skyGradient : l'eau reste bleue.
vec3 skyHaze(vec3 dir, vec3 sunW, float k) { // k : part de la bande lumineuse
    float sunH = sunW.y, toSun = 0.5 + 0.5 * dot(dir, sunW);
    float w = k * 0.75 * exp(-max(dir.y, 0.0) * 11.0) * smoothstep(-0.5, 0.0, dir.y) * dayF(sunH) * (1.0 - goldenF(sunH)) * (1.0 - rainStrength);
    return mix(skyGradient(dir, sunW), mix(vec3(0.80, 0.98, 1.18), vec3(1.78, 1.55, 1.28), toSun * toSun * toSun), w);
}

// Nuages peints : cumulus (épaisseur déduite du bruit, ombre propre vers le soleil, bords argentés)
// + voile de cirrus en altitude. Plans 2D : lisses, sans scintillement, très bon marché.
// cheap : reflets (moins d'octaves, pas de cirrus ; flous par les vagues de toute façon)
vec4 cloudLayer(vec3 dir, vec3 sunW, bool cheap) {
#ifdef CLOUDS
#ifdef VOLUMETRIC_CLOUDS
    if (!cheap) return vec4(0.0); // le ciel n'a que ses vrais nuages en volume, aucun voile plat
#endif
    if (dir.y < 0.015) return vec4(0.0);
    float sunH = sunW.y;
    vec3 L = sunLight(sunH) + moonLight(sunH) * 1.2;
    vec3 amb = skyAmbient(sunH);
    float mu = max(dot(dir, sunW), 0.0);
    float fade = smoothstep(0.015, 0.2, dir.y);
    float night = mix(0.45, 1.0, dayF(sunH));
    vec2 wind = vec2(frameTimeCounter * 0.004, frameTimeCounter * 0.0012);

    // cirrus : haut, étirés, translucides
    vec2 uc = dir.xz / (dir.y + 0.04) * 0.45 + cameraPosition.xz * 0.0001 + wind * 1.6;
    float ci = cheap ? 0.0 : fbm(uc * vec2(1.0, 2.6), 4);
    float ca = smoothstep(0.5, 0.85, ci) * 0.35 * (1.0 - rainStrength * 0.5);
    vec3 ccol = (L * 0.5 + amb * 1.2 + vec3(1.0, 0.14, 0.04) * goldenF(sunH) * 2.4) * night;
    vec4 res = vec4(ccol, ca * fade);

    // cumulus
    vec2 uv = dir.xz / (dir.y + 0.08) * 1.6 + cameraPosition.xz * 0.0004 + wind;
    float cov = CLOUD_COVERAGE + rainStrength * 0.3;
    float n = fbm(uv, cheap ? 3 : 5);
    float dens = smoothstep(1.0 - cov, 1.0 - cov + 0.16, n);
    if (dens > 0.0) {
        float thick = saturate((n - (1.0 - cov)) * 3.2);
        float n2 = fbm(uv + normalize(sunW.xz + 1e-4) * 0.16, cheap ? 2 : 4);
        float occl = saturate((n2 - (1.0 - cov)) * 3.2);
        vec3 col = L * (0.7 * exp(-occl * 3.2) + 0.06)          // sommets éclairés, coeurs ombrés
                 + amb * mix(1.25, 0.7, thick)                    // base plus sombre
                 + L * pow(mu, 4.0) * (1.0 - thick) * 1.3         // liseré argenté
                 + vec3(1.0, 0.11, 0.03) * goldenF(sunH) * (0.6 + 1.5 * pow(mu, 2.0)) * (1.0 - 0.4 * thick) * 3.0; // embrasement du couchant
        col *= night;
        float a = dens * fade * 0.95;
        res = vec4(mix(res.rgb, col, a), a + res.a * (1.0 - a));
    }
    return res;
#else
    return vec4(0.0);
#endif
}

// Aurore boréale (signature de la nuit) : rubans verts → violets, mouvants
vec3 aurora(vec3 dir, float sunH) {
#ifdef AURORA
    float k = nightF(sunH) * (1.0 - rainStrength) * smoothstep(0.03, 0.35, dir.y) * AURORA_STRENGTH;
    if (k <= 0.0) return vec3(0.0);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float h = 1.0 + float(i) * 0.045;
        vec2 uv = dir.xz / dir.y * h * 0.55;
        float w = fbm(uv * vec2(0.6, 1.2) + vec2(frameTimeCounter * 0.02, 0.0), 2);
        float band = 1.0 - abs(sin(uv.x * 1.3 + w * 4.0 + frameTimeCounter * 0.05) );
        band = pow(band, 4.5) * smoothstep(0.35, 0.7, w);
        vec3 c = mix(vec3(0.15, 1.0, 0.55), vec3(0.55, 0.25, 1.0), float(i) / 3.0);
        sum += c * band * (1.0 - float(i) / 5.0);
    }
    return sum * 0.11 * k;
#else
    return vec3(0.0);
#endif
}

// distorsion de la carte d'ombre (plus de détail près du joueur)
vec3 distortShadow(vec3 p) {
    float f = length(p.xy) * 0.88 + 0.12;
    return vec3(p.xy / f, p.z * 0.25);
}

float linearDepth(float d) { return (2.0 * near * far) / (far + near - (d * 2.0 - 1.0) * (far - near)); }
vec3 screenToView(vec2 uv, float depth) {
    vec4 p = gbufferProjectionInverse * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
    return p.xyz / p.w;
}
vec2 lmNormalize(vec2 lm) { return saturate((lm - 1.0 / 32.0) * 16.0 / 15.0); }
#endif
