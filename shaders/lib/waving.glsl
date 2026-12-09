// Animation du vent sur la végétation
#ifndef WAVING_GLSL
#define WAVING_GLSL
#include "/lib/common.glsl"

vec3 windOffsetAt(vec3 wp, float time) {
    float t = time * WAVING_SPEED;
    float gust = sin(t * 0.43 + wp.x * 0.045 + wp.z * 0.031) * 0.5 + 0.5;
    float a = sin(t * 1.65 + wp.x * 0.55 + wp.z * 0.37 + wp.y * 0.2);
    float b = sin(t * 2.85 + wp.x * 1.21 - wp.z * 0.83) * 0.4;
    float c = sin(t * 4.30 - wp.x * 2.10 + wp.z * 1.70) * 0.15;
    float w = (a + b + c) * (0.35 + 0.65 * gust) * (1.0 + rainStrength * 0.8);
    return vec3(w, 0.0, w * 0.55 + c * 0.4) + vec3(0.25, 0.0, 0.12) * gust * (1.0 + rainStrength);
}

vec3 windOffset(vec3 wp) {
    wp = wrapWorld(wp);
    vec3 o = windOffsetAt(wp, frameTimeCounter);
    float b = timeWrapBlend();
    if (b > 0.0) o = mix(o, windOffsetAt(wp, frameTimeCounter - TIME_WRAP), b);
    return o;
}

vec3 applyWaving(vec3 playerPos, int id, bool isTop, float skylight) {
    float amt = 0.0;
#ifdef WAVING_PLANTS
    if (id == 10001 && isTop) amt = 0.11;
    else if (id == 10002) amt = isTop ? 0.18 : 0.09;
    else if (id == 10003 && isTop) amt = 0.09;
    else if (id == 10008) amt = 0.04;
#endif
#ifdef WAVING_LEAVES
    if (id == 10004) amt = 0.045;
#endif
    if (amt <= 0.0) return playerPos;
    amt *= WAVING_STRENGTH * smoothstep(0.2, 0.7, skylight);
    vec3 wp = playerPos + cameraPosition;
    return playerPos + windOffset(wp) * amt;
}
#endif
