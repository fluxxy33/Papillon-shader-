// Propagation de la lumière colorée (après la passe d'ombre)
// Chaque image : une case de propagation. Le volume de la précédente image est lu
// avec le décalage dû au déplacement de la caméra, puis écrit dans l'autre volume.
#include "/lib/common.glsl"
#include "/lib/voxel.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
const ivec3 workGroups = ivec3(16, 8, 16);

#ifdef USE_VOXEL_LIGHT
layout(r32ui) uniform readonly uimage3D voxelImg;
layout(rgba16f) uniform image3D lightImgA;
layout(rgba16f) uniform image3D lightImgB;
uniform vec3 previousCameraPosition;

// lecture par le chemin des textures (cache de texels) plutôt que par imageLoad : mêmes valeurs
vec3 loadPrev(ivec3 q, bool even) {
    if (any(lessThan(q, ivec3(0))) || any(greaterThanEqual(q, VOXEL_SIZE))) return vec3(0.0);
    return even ? texelFetch(lightSamplerA, q, 0).rgb : texelFetch(lightSamplerB, q, 0).rgb;
}
#endif

void main() {
#ifdef USE_VOXEL_LIGHT
    ivec3 p = ivec3(gl_GlobalInvocationID);
    if (any(greaterThanEqual(p, VOXEL_SIZE))) return;
    bool even = (frameCounter & 1) == 0;
    uint code = imageLoad(voxelImg, p).r;
    ivec3 shift = voxelOrigin(cameraPosition) - voxelOrigin(previousCameraPosition);
    ivec3 q = p + shift;

    vec3 L = vec3(0.0);
    if ((code & VOXEL_SOLID) == 0u) {
        vec3 n0 = loadPrev(q + ivec3( 1, 0, 0), even);
        vec3 n1 = loadPrev(q + ivec3(-1, 0, 0), even);
        vec3 n2 = loadPrev(q + ivec3( 0, 1, 0), even);
        vec3 n3 = loadPrev(q + ivec3( 0,-1, 0), even);
        vec3 n4 = loadPrev(q + ivec3( 0, 0, 1), even);
        vec3 n5 = loadPrev(q + ivec3( 0, 0,-1), even);
        vec3 avg = (n0 + n1 + n2 + n3 + n4 + n5) / 6.0;
        vec3 mx = max(max(max(n0, n1), max(n2, n3)), max(n4, n5));
        // mélange moyenne / maximum : contours arrondis, portée proche du vanilla
        L = mix(avg, mx, 0.6) * 0.915;
    }
    vec3 em = voxelLightColor(code & 255u);
    L = max(L, em);
    if (max(L.r, max(L.g, L.b)) < 0.002) L = vec3(0.0);
    if (even) imageStore(lightImgB, p, vec4(L, 1.0));
    else      imageStore(lightImgA, p, vec4(L, 1.0));
#endif
}
