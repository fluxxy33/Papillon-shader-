// Lumière colorée propagée (remplissage par voisinage dans un volume de voxels)
//  1. passe d'ombre (shadow.vsh) : chaque bloc écrit son code dans voxelImg
//     (bit 8 = bloc plein qui arrête la lumière, bits 0-7 = type de source)
//  2. shadowcomp : propagation de la lumière, une case par image, en alternant
//     deux volumes (lightImgA / lightImgB) qui suivent la caméra
//  3. éclairage : lecture du volume écrit à cette image (sampleColoredLight)
// Nécessite Iris avec images personnalisées ; sinon la lumière vanilla est utilisée.
#ifndef VOXEL_GLSL
#define VOXEL_GLSL
#include "/lib/common.glsl"

#if defined COLORED_LIGHTING && defined IRIS_FEATURE_CUSTOM_IMAGES
#define USE_VOXEL_LIGHT
#endif

const ivec3 VOXEL_SIZE = ivec3(128, 64, 128);
const uint VOXEL_SOLID = 256u;

// origine du volume (coin bas) en coordonnées monde entières
ivec3 voxelOrigin(vec3 camPos) { return ivec3(floor(camPos)) - VOXEL_SIZE / 2; }

// couleur (linéaire) et intensité de la lumière émise, selon le type de source
vec3 voxelLightColor(uint code) {
    switch (int(code)) {
        case 1:  return vec3(1.00, 0.66, 0.36) * 1.00; // torche, feu, lanterne (jaune chaud, pas orange saturé)
        case 2:  return vec3(0.20, 0.70, 1.00) * 0.90; // âme
        case 3:  return vec3(1.00, 0.10, 0.04) * 0.55; // torche de redstone
        case 4:  return vec3(1.00, 0.72, 0.38) * 1.10; // pierre lumineuse
        case 5:  return vec3(0.62, 0.86, 1.00) * 1.05; // lanterne aquatique
        case 6:  return vec3(1.00, 0.55, 0.22) * 1.05; // champilampe, citrouille
        case 7:  return vec3(0.45, 1.00, 0.35) * 1.00; // grenoblin vert
        case 8:  return vec3(1.00, 0.45, 0.95) * 1.00; // grenoblin perlé
        case 9:  return vec3(0.92, 0.85, 1.00) * 0.90; // barre de l'End
        case 10: return vec3(1.00, 0.30, 0.06) * 0.35; // magma
        case 11: return vec3(0.55, 0.18, 1.00) * 0.70; // obsidienne pleureuse
        case 12: return vec3(1.00, 0.68, 0.40) * 1.05; // lampe de redstone
        case 13: return vec3(1.00, 0.72, 0.48) * 1.00; // ampoule de cuivre
        case 14: return vec3(0.45, 1.00, 0.62) * 0.95; // cuivre (vert)
        case 15: return vec3(1.00, 0.55, 0.22) * 0.45; // bougies
        case 16: return vec3(0.68, 0.35, 1.00) * 0.30; // améthyste
        case 18: return vec3(0.35, 0.95, 0.80) * 0.55; // cornichon de mer
        case 20: return vec3(1.00, 0.48, 0.18) * 0.75; // fourneau allumé
        case 21: return vec3(0.25, 0.75, 0.95) * 0.35; // sculk, enchantement
        case 22: return vec3(1.00, 0.12, 0.05) * 0.40; // minerai de redstone
        case 23: return vec3(0.55, 0.95, 0.70) * 0.35; // lichen lumineux
        case 30: return vec3(1.00, 0.38, 0.08) * 1.20; // lave
        case 31: return vec3(0.55, 0.20, 1.00) * 0.80; // portail du Nether
    }
    return vec3(0.0);
}

// code voxel d'un bloc (identifiant de block.properties)
uint voxelCodeFromId(int id) {
    if (id >= 10100 && id <= 10129) {
        uint c = uint(id - 10100 + 1);
        // sources qui sont aussi des blocs pleins (arrêtent la lumière autour d'elles)
        bool solid = id == 10103 || id == 10104 || id == 10105 || id == 10106 || id == 10107
                  || id == 10109 || id == 10110 || id == 10111 || id == 10112;
        return c | (solid ? VOXEL_SOLID : 0u);
    }
    if (id == 10007) return 30u;  // lave
    if (id == 10012) return 31u;  // portail du Nether
    // végétation, verre, eau, lianes : laissent passer la lumière
    if (id >= 10001 && id <= 10015) return 0u;
    // tout autre bloc du terrain : plein
    return VOXEL_SOLID;
}

#ifdef USE_VOXEL_LIGHT
uniform sampler3D lightSamplerA;
uniform sampler3D lightSamplerB;

// lumière colorée à une position relative au joueur (alpha = poids 0..1
// qui s'annule près des bords du volume)
vec4 sampleColoredLight(vec3 playerPos) {
    vec3 wp = playerPos + cameraPosition;
    vec3 c = wp - vec3(voxelOrigin(cameraPosition));
    vec3 uv = c / vec3(VOXEL_SIZE);
    vec3 edge = min(uv, 1.0 - uv) * vec3(VOXEL_SIZE);
    float w = saturate(min(min(edge.x, edge.y), edge.z) / 6.0 - 0.3);
    if (w <= 0.0) return vec4(0.0);
    vec3 l = (frameCounter & 1) == 0 ? texture(lightSamplerB, uv).rgb : texture(lightSamplerA, uv).rgb;
    return vec4(l, w);
}
#endif

#endif
