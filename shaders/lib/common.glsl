// Uniformes et fonctions utilitaires partagées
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
uniform vec3 moonPosition;
uniform vec3 shadowLightPosition;
uniform vec3 cameraPosition;
uniform vec3 fogColor;
uniform vec3 skyColor;
uniform float frameTimeCounter;
uniform float frameTime;
uniform float rainStrength;
uniform float thunderStrength;
uniform float wetness;
uniform float viewWidth;
uniform float viewHeight;
uniform float near;
uniform float far;
uniform float nightVision;
uniform float blindness;
uniform int worldTime;
uniform int isEyeInWater;
uniform int frameCounter;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;
uniform ivec2 eyeBrightnessSmooth;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

// Profondeur du bras/main (OptiFine & Iris)
const float HAND_DEPTH = 0.56;

float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
float sqr(float x) { return x * x; }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

vec3 toLinear(vec3 c) { return pow(c, vec3(2.2)); }

vec3 projectAndDivide(mat4 m, vec3 p) {
    vec4 h = m * vec4(p, 1.0);
    return h.xyz / h.w;
}
vec3 screenToView(vec2 uv, float depth) {
    return projectAndDivide(gbufferProjectionInverse, vec3(uv, depth) * 2.0 - 1.0);
}
vec3 viewToScreen(vec3 v) {
    return projectAndDivide(gbufferProjection, v) * 0.5 + 0.5;
}
vec3 viewToPlayer(vec3 v) {
    return mat3(gbufferModelViewInverse) * v + gbufferModelViewInverse[3].xyz;
}
float linearizeDepth(float d) {
    return (2.0 * near * far) / (far + near - (d * 2.0 - 1.0) * (far - near));
}

// Encodage octaédrique des normales -> [0,1]^2
vec2 papSignNotZero(vec2 v) { return vec2(v.x >= 0.0 ? 1.0 : -1.0, v.y >= 0.0 ? 1.0 : -1.0); }
vec2 encodeNormal(vec3 n) {
    n /= abs(n.x) + abs(n.y) + abs(n.z);
    vec2 e = n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * papSignNotZero(n.xy);
    return e * 0.5 + 0.5;
}
vec3 decodeNormal(vec2 e) {
    e = e * 2.0 - 1.0;
    vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
    if (n.z < 0.0) n.xy = (1.0 - abs(n.yx)) * papSignNotZero(n.xy);
    return normalize(n);
}

// frameTimeCounter revient à 0 toutes les heures : on fond l'animation de la
// dernière minute vers l'état qui suivra la remise à zéro (aucun saut visible)
const float TIME_WRAP = 3600.0;
float timeWrapBlend() { return smoothstep(TIME_WRAP - 60.0, TIME_WRAP, frameTimeCounter); }

// Coordonnées monde ramenées dans une plage précise (évite tremblements et
// motifs pixelisés à des milliers de blocs du spawn). Le repli se fait sur la
// position de la caméra et non point par point : un mod() par point créait une
// couture visible en x = 0 / z = 0 (le bruit n'a pas une période de 16384 blocs).
// Le seul saut restant survient quand la caméra franchit x ou z = ±8192 (+16384k).
const float WORLD_WRAP = 16384.0;
vec2 cameraWrapOffset() {
    vec2 c = cameraPosition.xz;
    return (mod(c + WORLD_WRAP * 0.5, WORLD_WRAP) - WORLD_WRAP * 0.5) - c;
}
vec2 wrapWorld(vec2 p) { return p + cameraWrapOffset(); }
vec3 wrapWorld(vec3 p) { vec2 o = cameraWrapOffset(); return vec3(p.x + o.x, p.y, p.z + o.y); }

// Bruit "interleaved gradient" (dithering)
float ign(vec2 p) {
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}
float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float hash13(vec3 p3) {
    p3 = fract(p3 * 0.1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

// Disque de Vogel (échantillonnage uniforme)
vec2 vogelDisk(int i, int n, float phi) {
    float r = sqrt((float(i) + 0.5) / float(n));
    float theta = float(i) * 2.39996323 + phi;
    return r * vec2(cos(theta), sin(theta));
}

// Fonctions de phase
float phaseHG(float mu, float g) {
    float g2 = g * g;
    return (1.0 - g2) / (4.0 * PI * pow(max(1.0 + g2 - 2.0 * g * mu, 1e-4), 1.5));
}
float phaseRayleigh(float mu) { return 3.0 / (16.0 * PI) * (1.0 + mu * mu); }

// Lightmap compactée dans un canal 16 bits (alpha des tampons toujours = 1)
float packLightmap(vec2 lm) {
    vec2 q = floor(clamp(lm, 0.0, 1.0) * 255.0 + 0.5);
    return (q.x * 256.0 + q.y) / 65535.0;
}
vec2 unpackLightmap(float v) {
    float q = floor(v * 65535.0 + 0.5);
    return vec2(floor(q / 256.0), mod(q, 256.0)) / 255.0;
}

// Lightmap vanilla -> [0,1]
vec2 cleanLightmap(vec2 lm) { return clamp((lm - 0.03125) * 1.06667, 0.0, 1.0); }

#endif
