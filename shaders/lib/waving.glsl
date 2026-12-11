// Animation du vent sur la végétation
#ifndef WAVING_GLSL
#define WAVING_GLSL
#include "/lib/common.glsl"
#include "/lib/noise.glsl"

// Vent : rafales qui traversent le paysage (vagues sur les champs d'herbe),
// balancement lent, frémissement rapide des feuilles
vec3 windOffsetAt(vec3 wp, float time) {
    float t = time * WAVING_SPEED;
    const vec2 windDir = vec2(0.91, 0.41);
    // front de rafale qui avance dans le sens du vent
    vec2 g = wp.xz * 0.045 - windDir * t * 0.9;
    float gust = valueNoise(g) * 0.7 + valueNoise(g * 2.3 + 7.1) * 0.3;
    gust = smoothstep(0.2, 0.85, gust);
    float strength = (0.3 + 1.1 * gust) * (1.0 + rainStrength * 0.9 + thunderStrength * 0.6);
    // balancement autour de la position penchée
    float sway = sin(t * 1.9 + dot(wp.xz, vec2(0.55, 0.37)) + wp.y * 0.3) * 0.45
               + sin(t * 3.3 + wp.x * 1.17 - wp.z * 0.83) * 0.2;
    float flutter = sin(t * 8.5 + wp.x * 3.1 + wp.z * 2.7 + wp.y * 4.0) * 0.12 * (0.4 + gust);
    vec2 bend = windDir * (gust * 0.8 + sway * strength * 1.0);
    return vec3(bend.x + flutter, -gust * 0.15, bend.y - flutter * 0.6);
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
    if (id == 10001 && isTop) amt = 0.24;
    else if (id == 10002) amt = isTop ? 0.34 : 0.17;
    else if (id == 10003 && isTop) amt = 0.18;
    else if (id == 10008) amt = 0.04;
#endif
#ifdef WAVING_LEAVES
    if (id == 10004) amt = 0.09;
#endif
    if (amt <= 0.0) return playerPos;
    amt *= WAVING_STRENGTH * smoothstep(0.2, 0.7, skylight);
    vec3 wp = playerPos + cameraPosition;
    return playerPos + windOffset(wp) * amt;
}
#endif
