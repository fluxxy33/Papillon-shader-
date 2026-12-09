// Identifiants de blocs (voir block.properties)
#ifndef MATERIALS_GLSL
#define MATERIALS_GLSL
#include "/lib/common.glsl"

#define ID_PLANT        10001
#define ID_TALL_UPPER   10002
#define ID_TALL_LOWER   10003
#define ID_LEAVES       10004
#define ID_EMISSIVE     10005
#define ID_TORCH        10006
#define ID_LAVA         10007
#define ID_VINE         10008
#define ID_ORE          10009
#define ID_WATER        10010
#define ID_GLASS        10011
#define ID_PORTAL       10012
#define ID_END_PORTAL   10013
#define ID_FOLIAGE      10014
#define ID_EMISSIVE_SOFT 10015

#define ENT_GLOWING     10020
#define ENT_LIGHTNING   10021

void getMaterial(int id, vec3 srgb, out float sss, out float emission) {
    sss = 0.0;
    emission = 0.0;
    float l = luma(srgb);
    float maxc = max(srgb.r, max(srgb.g, srgb.b));
    float minc = min(srgb.r, min(srgb.g, srgb.b));
    if (id == ID_PLANT || id == ID_TALL_UPPER || id == ID_TALL_LOWER) sss = 1.0;
    else if (id == ID_LEAVES) sss = 0.65;
    else if (id == ID_VINE || id == ID_FOLIAGE) sss = 0.8;
    else if (id == ID_EMISSIVE) emission = 0.12 + pow(l, 1.6) * 0.95;
    else if (id == ID_EMISSIVE_SOFT) emission = smoothstep(0.35, 0.9, maxc) * 0.6;
    else if (id == ID_TORCH) emission = smoothstep(0.62, 0.92, maxc) * 1.1;
    else if (id == ID_LAVA) emission = 0.65 + l * 0.6;
    else if (id == ID_PORTAL) emission = 0.8;
#ifdef GLOWING_ORES
    else if (id == ID_ORE) {
        float sat = (maxc - minc) / max(maxc, 1e-3);
        emission = smoothstep(0.35, 0.65, sat) * 0.35;
    }
#endif
    else if (id == ENT_GLOWING) emission = 0.25 + l * 0.6;
    else if (id == ENT_LIGHTNING) emission = 3.0;
}
#endif
